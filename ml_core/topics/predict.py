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

from ml_core.schemas import Chunk, Topic, TopicPrediction
from ml_core.text_normalize import normalize_for_training

LOGGER = logging.getLogger(__name__)

DEFAULT_CONFIG_PATH = Path("ml/topics/configs/topics_config.yaml")
REPO_ROOT = Path(__file__).resolve().parents[2]
EMPTY_TOPICS_MSG = "Cannot classify chunks without available topics."


def load_topics_config(config_path: str | Path | None = None) -> dict[str, Any]:
    """Load Model C topic classification configuration from YAML.

    Parameters
    ----------
    config_path : str | Path | None
        Optional explicit path to the YAML config file. If None, checks the
        TOPICS_CONFIG_PATH environment variable, then falls back to default paths.

    Returns
    -------
    dict[str, Any]
        Loaded configuration dictionary, or an empty dictionary if not found.
    """
    if config_path is not None:
        path = Path(config_path)
    else:
        env_path = os.getenv("TOPICS_CONFIG_PATH")
        if env_path and Path(env_path).is_file():
            path = Path(env_path)
        elif DEFAULT_CONFIG_PATH.is_file():
            path = DEFAULT_CONFIG_PATH
        else:
            # Fallback relative to repository root based on file location
            repo_root_path = (
                Path(__file__).resolve().parents[2] / "ml" / "topics" / "configs" / "topics_config.yaml"
            )
            if repo_root_path.is_file():
                path = repo_root_path
            else:
                LOGGER.warning("topics_config.yaml not found at default paths.")
                return {}

    if not path.is_file():
        LOGGER.warning("topics_config.yaml not found at %s", path)
        return {}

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
) -> np.ndarray:
    """Blend chunk probabilities with neighbors & lecture mean within each lecture_id."""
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
        mat = np.array([[probs[pi] for pi in chunk_pair_indices[ci]] for ci in ordered], dtype=np.float64)
        lec_mean = mat.mean(axis=0)
        for pos, ci in enumerate(ordered):
            nbrs = [mat[j] for j in (pos - 1, pos + 1) if 0 <= j < len(ordered)]
            nbr_mean = np.mean(nbrs, axis=0) if nbrs else mat[pos]
            ctx = neighbor_weight * nbr_mean + (1.0 - neighbor_weight) * lec_mean
            blended = (1.0 - smoothing_alpha) * mat[pos] + smoothing_alpha * ctx
            for col_idx, pi in enumerate(chunk_pair_indices[ci]):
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
) -> list[TopicPrediction]:
    """Select one winning TopicPrediction per chunk from pairwise match probabilities."""
    final_probs = smooth_lecture_pair_scores(
        chunks, chunk_group_ids, pairs, probs, smoothing_alpha, neighbor_weight
    )
    grouped: list[list[tuple[Topic, float]]] = [[] for _ in chunks]
    for idx, (_chunk, topic) in enumerate(pairs):
        grouped[int(chunk_group_ids[idx])].append((topic, float(final_probs[idx])))

    predictions: list[TopicPrediction] = []
    for chunk, cand_scores in zip(chunks, grouped, strict=True):
        domain_scores = [(t, p) for t, p in cand_scores if t.name.strip().lower() != "other"]
        other_entry = next(((t, p) for t, p in cand_scores if t.name.strip().lower() == "other"), None)
        if not domain_scores:
            chosen_topic, raw_conf = max(cand_scores, key=lambda item: item[1])
        else:
            best_dom_topic, best_dom_p = max(domain_scores, key=lambda item: item[1])
            if other_entry is not None and (best_dom_p < other_threshold or other_entry[1] > best_dom_p):
                chosen_topic = other_entry[0]
                raw_conf = (
                    other_entry[1] if best_dom_p >= other_threshold else max(other_entry[1], 1.0 - best_dom_p)
                )
            else:
                chosen_topic, raw_conf = best_dom_topic, best_dom_p
        conf = round(float(min(1.0, max(0.0, raw_conf))), 4)
        pred = TopicPrediction(chunk_id=chunk.chunk_id, topic_id=chosen_topic.topic_id, confidence=conf)
        predictions.append(pred)
    return predictions


def _classify_chunks_stub(
    chunks: list[Chunk],
    topics: list[Topic],
    resolved_config: dict[str, Any],
) -> list[TopicPrediction]:
    """Run deterministic TF-IDF + keyword stub classifier."""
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
    v1_section = resolved_config.get("v1", {})
    default_cfg = load_topics_config() if not v1_section else resolved_config
    default_v1 = default_cfg.get("v1", {}) if isinstance(default_cfg, dict) else {}
    raw_model_path = (
        v1_section.get("model_path") or resolved_config.get("model_path") or default_v1.get("model_path")
    )
    if not raw_model_path:
        LOGGER.error("No v1.model_path configured; falling back to stub.")
        return _classify_chunks_stub(chunks, topics, resolved_config)

    model_file = _resolve_repo_path(str(raw_model_path))
    if not model_file.is_file():
        LOGGER.error("Trained topics model artifact not found at %s; falling back to stub.", model_file)
        return _classify_chunks_stub(chunks, topics, resolved_config)

    try:
        bundle = _load_v1_bundle_cached(str(model_file.resolve()), model_file.stat().st_mtime_ns)
    except Exception:
        LOGGER.exception("Failed to load v1 topics model %s; falling back to stub.", model_file)
        return _classify_chunks_stub(chunks, topics, resolved_config)

    topics_by_course: dict[int, list[Topic]] = {}
    for topic in topics:
        topics_by_course.setdefault(topic.course_id, []).append(topic)

    featurizer = bundle["featurizer"]
    estimator = bundle["estimator"]
    try:
        x_pairs, chunk_group_ids, pairs = featurizer.transform_pairs(chunks, topics_by_course, topics)
        probs = estimator.predict_proba(x_pairs)[:, 1]
    except (ImportError, OSError, RuntimeError, ValueError) as exc:
        LOGGER.warning("v1 topics inference failed (%s); falling back to stub.", exc)
        return _classify_chunks_stub(chunks, topics, resolved_config)

    threshold = float(v1_section.get("threshold", bundle.get("other_threshold", 0.5)))
    smoothing_alpha = float(v1_section.get("smoothing_alpha", bundle.get("smoothing_alpha", 0.0)))
    neighbor_weight = float(v1_section.get("neighbor_weight", bundle.get("neighbor_weight", 0.70)))
    return select_predictions_from_pair_scores(
        chunks,
        chunk_group_ids,
        pairs,
        probs,
        threshold,
        smoothing_alpha=smoothing_alpha,
        neighbor_weight=neighbor_weight,
    )


def classify_chunks(
    chunks: list[Chunk],
    topics: list[Topic],
    config: dict[str, Any] | str | Path | None = None,
) -> list[TopicPrediction]:
    """Model C inference contract: classify chunks against syllabus topics."""
    if not chunks:
        return []
    if not topics:
        raise ValueError(EMPTY_TOPICS_MSG)

    resolved_config = _resolve_config(config)
    requested_version = (
        str(resolved_config.get("model_version") or os.getenv("TOPICS_MODEL_VERSION", "stub")).strip().lower()
    )
    if requested_version == "v1":
        return classify_chunks_v1(chunks, topics, resolved_config)
    return _classify_chunks_stub(chunks, topics, resolved_config)
