"""Model C topic classification inference (Issues #23, #51, #54, #55).

Supports both the deterministic TF-IDF/keyword stub (`stub`) and the trained
pairwise candidate-matching classifier (`v1`) selected via registry/env var.
"""

import logging
import os
from functools import cache
from pathlib import Path
from typing import Any

import joblib
import numpy as np
import yaml
from sklearn.feature_extraction.text import TfidfVectorizer

from ml_core.registry import get_predictor
from ml_core.schemas import Chunk, Topic, TopicPrediction
from ml_core.text_normalize import normalize_for_training
from ml_core.topics.ensemble import decode_viterbi_carry_through

LOGGER = logging.getLogger(__name__)

DEFAULT_CONFIG_PATH = Path("ml/topics/configs/topics_config.yaml")
REPO_ROOT = Path(__file__).resolve().parents[2]
EMPTY_TOPICS_MSG = "Cannot classify chunks without available topics."


def load_topics_config(config_path: str | Path | None = None) -> dict[str, Any]:
    """Load Model C topic classification configuration from YAML."""
    if config_path is not None:
        path = Path(config_path)
        if not path.is_file():
            raise FileNotFoundError(f"Topics config not found at {path}")
    else:
        env_path = os.getenv("TOPICS_CONFIG_PATH")
        if env_path:
            path = Path(env_path)
            if not path.is_file():
                raise FileNotFoundError(f"TOPICS_CONFIG_PATH file not found at {path}")
        elif DEFAULT_CONFIG_PATH.is_file():
            path = DEFAULT_CONFIG_PATH
        else:
            path = REPO_ROOT / DEFAULT_CONFIG_PATH
            if not path.is_file():
                raise FileNotFoundError(f"Default topics_config.yaml not found at {path}")

    with path.open("r", encoding="utf-8") as f:
        data = yaml.safe_load(f)
    return data or {}


def _build_topic_document(topic: Topic, keywords_dict: dict[str, list[str]] | None = None) -> str:
    """Enrich topic description with keywords and normalize for TF-IDF matching."""
    extra: list[str] = []
    if keywords_dict:
        if topic.name in keywords_dict:
            extra = keywords_dict[topic.name]
        else:
            t_lower = topic.name.lower()
            for k, v in keywords_dict.items():
                if k.lower() == t_lower:
                    extra = v
                    break
    extra_keywords = " ".join(extra)
    raw_doc = f"{topic.name} {topic.description} {extra_keywords}"
    return normalize_for_training(raw_doc)


def _classify_single_chunk(
    chunk: Chunk,
    candidate_topics: list[Topic],
    vectorizer: TfidfVectorizer,
    topic_matrix: Any,
    threshold: float = 0.05,
) -> TopicPrediction:
    """Classify one chunk using TF-IDF cosine similarity against candidate topic vectors."""
    other_topic = next((t for t in candidate_topics if t.name.lower() == "other"), None)
    clean_text = normalize_for_training(chunk.text)

    if not clean_text.strip():
        fallback_id = other_topic.topic_id if other_topic else candidate_topics[0].topic_id
        return TopicPrediction(chunk_id=chunk.chunk_id, topic_id=fallback_id, confidence=0.0)

    chunk_vec = vectorizer.transform([clean_text])
    similarities = (chunk_vec @ topic_matrix.T).toarray()[0]
    best_idx = int(similarities.argmax())
    best_score = float(similarities[best_idx])

    if best_score > threshold:
        chosen_topic = candidate_topics[best_idx]
        confidence = float(min(1.0, max(0.1, best_score * 1.5)))
    elif other_topic:
        chosen_topic = other_topic
        confidence = 0.5
    else:
        chosen_topic = candidate_topics[best_idx]
        confidence = 0.1

    return TopicPrediction(
        chunk_id=chunk.chunk_id,
        topic_id=chosen_topic.topic_id,
        confidence=round(confidence, 4),
    )


def _resolve_config(config: dict[str, Any] | str | Path | None) -> dict[str, Any]:
    if isinstance(config, (str, Path)):
        return load_topics_config(config)
    if isinstance(config, dict):
        return config
    return load_topics_config()


def _resolve_repo_path(path_value: str | Path) -> Path:
    path = Path(path_value)
    if path.is_file():
        return path
    candidate = REPO_ROOT / path
    return candidate if candidate.is_file() else path


@cache
def _load_v1_bundle_cached(resolved_path: str, mtime_ns: int) -> dict[str, Any]:
    del mtime_ns  # Keyed in @cache so disk loads occur once unless file changes.
    return joblib.load(resolved_path)


def smooth_lecture_pair_scores(
    chunks: list[Chunk],
    chunk_group_ids: np.ndarray,
    pairs: list[tuple[Chunk, Topic]],
    probs: np.ndarray,
    smoothing_alpha: float = 0.0,
    neighbor_weight: float = 0.70,
    normalize_domain_probs: bool = False,
) -> np.ndarray:
    """Blend domain-topic chunk probabilities with neighbors & lecture mean within each lecture_id."""
    if smoothing_alpha <= 0.0 or len(chunks) <= 1:
        return probs

    chunk_pair_indices: list[list[int]] = [[] for _ in chunks]
    for idx in range(len(pairs)):
        chunk_pair_indices[int(chunk_group_ids[idx])].append(idx)

    by_lecture: dict[tuple[int, int], list[int]] = {}
    for ci, chunk in enumerate(chunks):
        by_lecture.setdefault((chunk.course_id, chunk.lecture_id), []).append(ci)

    smoothed = np.array(probs, dtype=np.float64, copy=True)
    for chunk_idxs in by_lecture.values():
        if len(chunk_idxs) <= 1:
            continue
        ordered = sorted(
            chunk_idxs,
            key=lambda ci: (chunks[ci].slide_no if chunks[ci].slide_no is not None else ci, ci),
        )
        t_ids = [[pairs[pi][1].topic_id for pi in chunk_pair_indices[ci]] for ci in ordered]
        if any(ids != t_ids[0] for ids in t_ids):
            continue

        first_topics = [pairs[pi][1] for pi in chunk_pair_indices[ordered[0]]]
        is_domain = np.array([t.name.strip().lower() != "other" for t in first_topics], dtype=bool)
        if not is_domain.any():
            continue

        work_mat = np.array(
            [[probs[pi] for pi in chunk_pair_indices[ci]] for ci in ordered],
            dtype=np.float64,
        )
        if normalize_domain_probs:
            dom_sums = work_mat[:, is_domain].sum(axis=1, keepdims=True)
            safe_sums = np.where(dom_sums > 0.0, dom_sums, 1.0)
            work_mat[:, is_domain] = work_mat[:, is_domain] / safe_sums

        lec_mean = work_mat.mean(axis=0)
        for pos, ci in enumerate(ordered):
            nbrs = [work_mat[j] for j in (pos - 1, pos + 1) if 0 <= j < len(ordered)]
            nbr_mean = np.mean(nbrs, axis=0) if nbrs else work_mat[pos]
            ctx = neighbor_weight * nbr_mean + (1.0 - neighbor_weight) * lec_mean
            blended = (1.0 - smoothing_alpha) * work_mat[pos] + smoothing_alpha * ctx
            for col_idx, pi in enumerate(chunk_pair_indices[ci]):
                # Keep "other" probability local to each slide so neighbor topic context does not smear it.
                if is_domain[col_idx]:
                    smoothed[pi] = blended[col_idx]
    return smoothed


def select_predictions_from_pair_scores(
    chunks: list[Chunk],
    chunk_group_ids: np.ndarray,
    pairs: list[tuple[Chunk, Topic]],
    probs: np.ndarray,
    other_threshold: float,
    smoothing_alpha: float = 0.0,
    neighbor_weight: float = 0.70,
    normalize_domain_probs: bool = False,
) -> list[TopicPrediction]:
    """Select one winning TopicPrediction per chunk from pairwise match probabilities."""
    final_probs = smooth_lecture_pair_scores(
        chunks,
        chunk_group_ids,
        pairs,
        probs,
        smoothing_alpha,
        neighbor_weight,
        normalize_domain_probs=normalize_domain_probs,
    )
    grouped: list[list[tuple[Topic, float]]] = [[] for _ in chunks]
    raw_dom_max: list[float] = [0.0 for _ in chunks]
    has_raw_dom: list[bool] = [False for _ in chunks]
    for idx, (_chunk, topic) in enumerate(pairs):
        ci = int(chunk_group_ids[idx])
        grouped[ci].append((topic, float(final_probs[idx])))
        if topic.name.strip().lower() != "other":
            raw_p = float(probs[idx])
            if not has_raw_dom[ci] or raw_p > raw_dom_max[ci]:
                raw_dom_max[ci] = raw_p
                has_raw_dom[ci] = True

    predictions: list[TopicPrediction] = []
    for ci, (chunk, cand_scores) in enumerate(zip(chunks, grouped, strict=True)):
        domain_scores = [(t, p) for t, p in cand_scores if t.name.strip().lower() != "other"]
        other_entry = next(((t, p) for t, p in cand_scores if t.name.strip().lower() == "other"), None)
        if not domain_scores:
            chosen_topic, raw_conf = max(cand_scores, key=lambda item: item[1])
        else:
            best_dom_topic, best_dom_p = max(domain_scores, key=lambda item: item[1])
            dom_gate_score = max(best_dom_p, raw_dom_max[ci]) if has_raw_dom[ci] else best_dom_p
            if other_entry is not None and (
                dom_gate_score < other_threshold or other_entry[1] > dom_gate_score
            ):
                chosen_topic = other_entry[0]
                raw_conf = (
                    other_entry[1]
                    if dom_gate_score >= other_threshold
                    else max(other_entry[1], 1.0 - dom_gate_score)
                )
            else:
                chosen_topic, raw_conf = best_dom_topic, best_dom_p
        conf = round(float(min(1.0, max(0.0, raw_conf))), 4)
        pred = TopicPrediction(chunk_id=chunk.chunk_id, topic_id=chosen_topic.topic_id, confidence=conf)
        predictions.append(pred)
    return predictions


def classify_chunks_stub(
    chunks: list[Chunk],
    topics: list[Topic],
    config: dict[str, Any] | str | Path | None = None,
) -> list[TopicPrediction]:
    """Run deterministic TF-IDF + keyword stub classifier."""
    if not chunks:
        return []
    if not topics:
        raise ValueError(EMPTY_TOPICS_MSG)

    resolved_config = _resolve_config(config)
    stub_section = resolved_config.get("stub", {})
    if isinstance(stub_section, dict) and "threshold" in stub_section:
        threshold = float(stub_section["threshold"])
    elif "similarity_cutoff" in resolved_config:
        threshold = float(resolved_config["similarity_cutoff"])
    elif "threshold" in resolved_config:
        threshold = float(resolved_config["threshold"])
    else:
        threshold = 0.05

    keywords_dict: dict[str, list[str]] = (
        resolved_config.get("keywords") or resolved_config.get("topic_keywords") or {}
    )
    topics_by_course: dict[int, list[Topic]] = {}
    for topic in topics:
        topics_by_course.setdefault(topic.course_id, []).append(topic)

    vectorizers: dict[int, tuple[TfidfVectorizer, Any]] = {}
    for course_id, course_topics in topics_by_course.items():
        docs = [_build_topic_document(t, keywords_dict) for t in course_topics]
        vec = TfidfVectorizer(token_pattern=r"(?u)\b\w+\b")
        mat = vec.fit_transform(docs)
        vectorizers[course_id] = (vec, mat)

    predictions: list[TopicPrediction] = []
    for chunk in chunks:
        cands = topics_by_course.get(chunk.course_id) or topics
        vec, mat = vectorizers.get(chunk.course_id, (None, None))
        if vec is None:
            docs = [_build_topic_document(t, keywords_dict) for t in cands]
            vec = TfidfVectorizer(token_pattern=r"(?u)\b\w+\b")
            mat = vec.fit_transform(docs)
        predictions.append(_classify_single_chunk(chunk, cands, vec, mat, threshold=threshold))
    return predictions


def _load_validated_v1_bundle(resolved_config: dict[str, Any]) -> tuple[dict[str, Any], dict[str, Any]]:
    """Resolve v1 artifact path, load bundle from disk/cache, and verify bundled E5 weights."""
    v1_section = resolved_config.get("v1", {})
    default_cfg = (
        load_topics_config()
        if not isinstance(v1_section, dict) or "model_path" not in v1_section
        else resolved_config
    )
    default_v1 = default_cfg.get("v1", {}) if isinstance(default_cfg, dict) else {}
    raw_model_path = (
        (v1_section.get("model_path") if isinstance(v1_section, dict) else None)
        or resolved_config.get("model_path")
        or (default_v1.get("model_path") if isinstance(default_v1, dict) else None)
    )
    if not raw_model_path:
        raise ValueError("Missing v1.model_path in topics configuration.")

    model_file = _resolve_repo_path(str(raw_model_path))
    if not model_file.is_file():
        raise FileNotFoundError(f"Trained topics v1 artifact not found at {model_file}")

    bundle = _load_v1_bundle_cached(str(model_file.resolve()), model_file.stat().st_mtime_ns)
    if not isinstance(bundle, dict) or "featurizer" not in bundle or "estimator" not in bundle:
        raise ValueError(f"Invalid topics v1 bundle in {model_file}: expected 'featurizer' and 'estimator'.")

    featurizer = bundle["featurizer"]
    if getattr(featurizer, "use_e5_embeddings", False):
        e5_rel = bundle.get("e5_dir", "e5_encoder")
        e5_dir = model_file.parent / str(e5_rel)
        if e5_dir.is_dir():
            featurizer.e5_model_name = str(e5_dir)
        elif not Path(str(featurizer.e5_model_name)).is_dir():
            raise FileNotFoundError(
                f"Bundled E5 encoder directory not found at {e5_dir}; pull DVC artifact or bundle weights."
            )
    resolved_v1 = v1_section if isinstance(v1_section, dict) else {}
    return bundle, resolved_v1


def _decode_v1_predictions(
    chunks: list[Chunk],
    chunk_group_ids: np.ndarray,
    pairs: list[tuple[Chunk, Topic]],
    probs: np.ndarray,
    bundle: dict[str, Any],
    v1_section: dict[str, Any],
) -> list[TopicPrediction]:
    """Route v1 candidate scores through Carry-Through Viterbi or legacy smoother."""
    mode = str(v1_section.get("decoder_mode", bundle.get("decoder_mode", "legacy"))).strip().lower()
    if mode == "viterbi_carry_through":
        estimator = bundle.get("estimator")
        calibrator = getattr(estimator, "confidence_calibrator", bundle.get("confidence_calibrator"))
        preds = decode_viterbi_carry_through(
            chunks,
            chunk_group_ids,
            pairs,
            probs,
            switch_penalty=float(v1_section.get("switch_penalty", bundle.get("switch_penalty", 7.5))),
            other_bias=float(v1_section.get("other_bias", bundle.get("other_bias", 0.4))),
            local_kernel_alpha=float(
                v1_section.get("local_kernel_alpha", bundle.get("local_kernel_alpha", 0.65))
            ),
            bookend_other_bonus=float(
                v1_section.get("bookend_other_bonus", bundle.get("bookend_other_bonus", 1.0))
            ),
            posterior_temperature=float(
                v1_section.get("posterior_temperature", bundle.get("posterior_temperature", 2.15))
            ),
            confidence_calibrator=calibrator,
        )
        assert isinstance(preds, list)
        return preds

    threshold = float(v1_section.get("threshold", bundle.get("other_threshold", 0.5)))
    smoothing_alpha = float(v1_section.get("smoothing_alpha", bundle.get("smoothing_alpha", 0.0)))
    neighbor_weight = float(v1_section.get("neighbor_weight", bundle.get("neighbor_weight", 0.70)))
    normalize_domain_probs = bool(
        v1_section.get("normalize_domain_probs", bundle.get("normalize_domain_probs", False))
    )
    return select_predictions_from_pair_scores(
        chunks,
        chunk_group_ids,
        pairs,
        probs,
        threshold,
        smoothing_alpha=smoothing_alpha,
        neighbor_weight=neighbor_weight,
        normalize_domain_probs=normalize_domain_probs,
    )


def classify_chunks_v1(
    chunks: list[Chunk],
    topics: list[Topic],
    config: dict[str, Any] | str | Path | None = None,
) -> list[TopicPrediction]:
    """Model C v1 inference: trained pairwise classifier with cached artifact loading."""
    if not chunks:
        return []
    if not topics:
        raise ValueError(EMPTY_TOPICS_MSG)

    resolved_config = _resolve_config(config)
    bundle, v1_section = _load_validated_v1_bundle(resolved_config)

    topics_by_course: dict[int, list[Topic]] = {}
    for topic in topics:
        topics_by_course.setdefault(topic.course_id, []).append(topic)

    featurizer = bundle["featurizer"]
    estimator = bundle["estimator"]
    x_pairs, chunk_group_ids, pairs = featurizer.transform_pairs(chunks, topics_by_course, topics)
    if hasattr(estimator, "predict_group_proba"):
        probs = estimator.predict_group_proba(x_pairs, chunk_group_ids)
    else:
        probs = estimator.predict_proba(x_pairs)[:, 1]
    return _decode_v1_predictions(chunks, chunk_group_ids, pairs, probs, bundle, v1_section)


def classify_chunks(
    chunks: list[Chunk],
    topics: list[Topic],
    config: dict[str, Any] | str | Path | None = None,
) -> list[TopicPrediction]:
    """Model C inference contract: select stub or trained version via ml_core.registry."""
    if not chunks:
        return []
    if not topics:
        raise ValueError(EMPTY_TOPICS_MSG)
    return get_predictor("topics")(chunks, topics, config=config)
