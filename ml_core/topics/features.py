"""Leak-free, topic-ID-agnostic pairwise feature engineering for Model C (Topics Classifier).

Features depend ONLY on normalized chunk text and static syllabus topic definitions
(Topic.name, Topic.description, YAML keywords). Zero topic_id, lecture_id, filename,
or label_source metadata is ever encoded. All stateful vectorizers/SVD are fitted
strictly on training texts inside fit() and only transformed on val/test.
"""

import logging
import math
import re
from functools import cache
from pathlib import Path
from typing import Any

import numpy as np
from sklearn.base import BaseEstimator, TransformerMixin
from sklearn.decomposition import TruncatedSVD
from sklearn.feature_extraction.text import TfidfVectorizer
from sklearn.preprocessing import normalize as l2_normalize

from ml_core.schemas import Chunk, Topic
from ml_core.text_normalize import normalize_for_training

LOGGER = logging.getLogger(__name__)

TOKEN_PATTERN = re.compile(r"(?u)\b\w+\b")
BASIC_STOPWORDS = frozenset(
    {
        "the",
        "and",
        "for",
        "with",
        "from",
        "that",
        "this",
        "into",
        "over",
        "under",
        "are",
        "was",
        "were",
        "have",
        "has",
        "not",
        "but",
        "use",
        "using",
        "used",
        "via",
    }
)
RANK_SIGNAL_NAMES = (
    "word_tfidf_cos",
    "char_tfidf_cos",
    "title_tfidf_cos",
    "svd_cos",
    "token_overlap_ratio",
    "keyword_hit_ratio",
)
LIGATURE_TABLE = str.maketrans(
    {"\ufb00": "ff", "\ufb01": "fi", "\ufb02": "fl", "\ufb03": "ffi", "\ufb04": "ffl"}
)
OTHER_INDICATOR_PHRASES = (
    "topics covered",
    "outline",
    "agenda",
    "objectives",
    "references",
    "thank you",
    "the end",
    "end of chapter",
    "end of lecture",
    "grading",
    "syllabus",
    "office hours",
    "table of contents",
    "material sources",
    "slides material",
    "any questions",
    "image sources",
)
CHAPTER_TITLE_PATTERN = re.compile(r"^(?:chapter|lecture|module|part)\s+\d+")


def _normalize_topic_text(text: str) -> str:
    """Normalize text for TopicPairwiseFeaturizer while unfolding PDF ligatures."""
    return normalize_for_training(text.translate(LIGATURE_TABLE))


def _compute_other_indicator_scores(chunk_norm: str) -> tuple[float, float]:
    """Compute bounded structural admin/outline cue score and short-slide flag."""
    wc = len(chunk_norm.split())
    phrase_hits = sum(1 for phrase in OTHER_INDICATOR_PHRASES if phrase in chunk_norm)
    is_chap_title = 1.0 if (wc <= 10 and CHAPTER_TITLE_PATTERN.match(chunk_norm)) else 0.0
    other_cue = min(1.0, (phrase_hits + is_chap_title) / 2.0)
    short_flag = 1.0 if wc <= 12 else 0.0
    return other_cue, short_flag


def extract_keywords_map(config: dict[str, Any] | None) -> dict[str, list[str]]:
    """Extract normalized lookup of topic keywords from YAML/dict config."""
    if not config:
        return {}
    raw = config.get("keywords") or config.get("topic_keywords") or {}
    return {str(k).strip().lower(): [str(w) for w in v] for k, v in raw.items() if isinstance(v, list)}


def build_topic_document(topic: Topic, keywords_map: dict[str, list[str]] | None = None) -> str:
    """Build normalized text representation for a syllabus topic."""
    kw_list: list[str] = []
    if keywords_map:
        kw_list = keywords_map.get(topic.name.strip().lower(), [])
    raw = f"{topic.name} {topic.description} {' '.join(kw_list)}"
    return _normalize_topic_text(raw)


def _tokenize_content(norm_text: str) -> list[str]:
    return [t for t in TOKEN_PATTERN.findall(norm_text) if len(t) > 1 and t not in BASIC_STOPWORDS]


def _bigrams(tokens: list[str]) -> set[tuple[str, str]]:
    return set(zip(tokens, tokens[1:], strict=False))


def _row_cosine(a: Any, b: Any) -> np.ndarray:
    """Compute pairwise cosine similarities between L2-normalized row-aligned matrices."""
    if hasattr(a, "multiply"):
        return np.asarray(a.multiply(b).sum(axis=1)).ravel()
    return np.sum(a * b, axis=1)


@cache
def _compiled_keyword_pattern(keyword: str) -> re.Pattern[str]:
    """Compile and cache word-boundary keyword regex (allowing simple plural for >3 char terms)."""
    escaped = re.escape(keyword)
    if len(keyword) <= 3:
        return re.compile(rf"(?<!\w){escaped}(?!\w)")
    return re.compile(rf"(?<!\w){escaped}(?:s|es)?(?!\w)")


def _has_keyword_match(chunk_norm: str, keyword: str) -> bool:
    """Check word-boundary keyword match using cached compiled pattern."""
    return bool(_compiled_keyword_pattern(keyword).search(chunk_norm))


def _compute_lexical_metrics(
    chunk_norm: str,
    chunk_tokens: set[str],
    chunk_bigrams: set[tuple[str, str]],
    topic: Topic,
    topic_norm: str,
    topic_keywords: list[str],
) -> tuple[float, float, float, float, float, float]:
    """Compute bounded lexical, title, bigram, and word-boundary keyword hit ratios."""
    t_tokens = set(_tokenize_content(topic_norm))
    overlap = len(chunk_tokens & t_tokens)
    t_recall = overlap / max(1, len(t_tokens))
    c_prec = overlap / max(1, len(chunk_tokens))

    title_tokens = set(_tokenize_content(_normalize_topic_text(topic.name)))
    title_rec = len(chunk_tokens & title_tokens) / max(1, len(title_tokens))

    t_bigrams = _bigrams(_tokenize_content(topic_norm))
    bg_rec = len(chunk_bigrams & t_bigrams) / max(1, len(t_bigrams)) if t_bigrams else 0.0

    norm_kws = [_normalize_topic_text(kw) for kw in topic_keywords if kw.strip()]
    kw_hits = sum(1 for kw in norm_kws if kw and _has_keyword_match(chunk_norm, kw))
    kw_ratio = kw_hits / max(1, len(norm_kws)) if norm_kws else 0.0

    phrase_terms = [kw for kw in norm_kws if " " in kw] + [_normalize_topic_text(topic.name)]
    phrase_hits = sum(1 for p in phrase_terms if p and p != "other" and _has_keyword_match(chunk_norm, p))
    phrase_score = min(phrase_hits, 5) / 5.0
    return t_recall, c_prec, title_rec, bg_rec, kw_ratio, phrase_score


def _append_relative_features(
    base_rows: list[list[float]],
    sig_indices: list[int],
    n_cands: int,
) -> list[list[float]]:
    """Append within-chunk relative mean/zscore/margin/max/rank features per chunk group."""
    mat = np.asarray(base_rows, dtype=np.float64)
    extras = np.zeros((n_cands, len(sig_indices) * 5), dtype=np.float64)
    for k, col in enumerate(sig_indices):
        vals = mat[:, col]
        mean_v = float(np.mean(vals))
        std_v = float(np.std(vals))
        max_v = float(np.max(vals))
        ranks = np.argsort(np.argsort(-vals)).astype(np.float64)
        denom = float(max(1, n_cands - 1))
        margin = np.empty(n_cands, dtype=np.float64)
        for i in range(n_cands):
            other_max = float(np.max(np.delete(vals, i))) if n_cands > 1 else vals[i]
            margin[i] = vals[i] - other_max
        offset = k * 5
        extras[:, offset] = vals - mean_v
        extras[:, offset + 1] = (vals - mean_v) / (std_v + 1e-6)
        extras[:, offset + 2] = margin
        extras[:, offset + 3] = max_v - vals
        extras[:, offset + 4] = ranks / denom
    return [row + extras[i].tolist() for i, row in enumerate(base_rows)]


_PASSAGE_EMB_CACHE: dict[tuple[int, str], np.ndarray] = {}
_MAX_PASSAGE_CACHE_SIZE = 4096


def _encode_passages_batched(encoder: Any, texts: list[str], batch_size: int) -> np.ndarray:
    """Batch-encode uncached 'passage: ...' texts per encoder instance with bounded memory."""
    enc_id = id(encoder)
    prefixed = [f"passage: {t}" for t in texts]
    missing = list(dict.fromkeys(p for p in prefixed if (enc_id, p) not in _PASSAGE_EMB_CACHE))
    if missing:
        if len(_PASSAGE_EMB_CACHE) + len(missing) > _MAX_PASSAGE_CACHE_SIZE:
            _PASSAGE_EMB_CACHE.clear()
        encoded = np.asarray(
            encoder.encode(
                missing,
                batch_size=batch_size,
                show_progress_bar=False,
                normalize_embeddings=True,
            ),
            dtype=np.float64,
        )
        for p_text, vec in zip(missing, encoded, strict=True):
            _PASSAGE_EMB_CACHE[(enc_id, p_text)] = vec
    return np.stack([_PASSAGE_EMB_CACHE[(enc_id, p)] for p in prefixed], axis=0)


@cache
def _get_cached_e5_encoder(model_name_or_path: str) -> Any:
    """Cache the frozen pretrained SentenceTransformer in worker/script memory."""
    from sentence_transformers import SentenceTransformer

    is_local_dir = Path(model_name_or_path).is_dir()
    return SentenceTransformer(model_name_or_path, local_files_only=is_local_dir)


@cache
def _encode_cached_topic_queries(model_name_or_path: str, queries: tuple[str, ...]) -> np.ndarray:
    """Cache normalized 'query: ...' embeddings for static syllabus topics."""
    encoder = _get_cached_e5_encoder(model_name_or_path)
    prefixed = [f"query: {text}" for text in queries]
    return np.asarray(
        encoder.encode(prefixed, batch_size=32, show_progress_bar=False, normalize_embeddings=True),
        dtype=np.float64,
    )


class TopicPairwiseFeaturizer(BaseEstimator, TransformerMixin):
    """Stateful fit-on-train-only pairwise encoder producing numeric feature matrices."""

    def __init__(
        self,
        svd_components: int = 64,
        word_ngram_max: int = 2,
        char_ngram_min: int = 3,
        char_ngram_max: int = 5,
        min_df: int = 1,
        use_e5_embeddings: bool = False,
        e5_model_name: str = "intfloat/multilingual-e5-small",
        e5_batch_size: int = 32,
        seed: int = 42,
        keywords_map: dict[str, list[str]] | None = None,
    ) -> None:
        self.svd_components = svd_components
        self.word_ngram_max = word_ngram_max
        self.char_ngram_min = char_ngram_min
        self.char_ngram_max = char_ngram_max
        self.min_df = min_df
        self.use_e5_embeddings = use_e5_embeddings
        self.e5_model_name = e5_model_name
        self.e5_batch_size = e5_batch_size
        self.seed = seed
        self.keywords_map = keywords_map or {}
        self._word_vec: TfidfVectorizer | None = None
        self._char_vec: TfidfVectorizer | None = None
        self._title_vec: TfidfVectorizer | None = None
        self._svd: TruncatedSVD | None = None
        self._e5_encoder: Any = None
        self.feature_names_: list[str] = []

    def __getstate__(self) -> dict[str, Any]:
        """Exclude heavy PyTorch encoder from joblib serialization (reloaded via @cache)."""
        state = dict(self.__dict__)
        state["_e5_encoder"] = None
        return state

    def _build_feature_names(self) -> list[str]:
        base = list(RANK_SIGNAL_NAMES) + [
            "chunk_token_precision",
            "title_token_recall",
            "bigram_overlap_ratio",
            "exact_phrase_hits",
            "is_other_candidate",
            "log_chunk_words",
            "domain_max_word_cos",
            "domain_max_kw_hit",
            "is_other_and_low_domain",
            "other_cue_score",
            "is_other_and_cue",
            "is_other_and_short",
            "is_domain_and_other_cue",
        ]
        sigs = list(RANK_SIGNAL_NAMES)
        if self.use_e5_embeddings:
            base.extend(["e5_cos", "e5_title_cos", "e5_desc_cos", "domain_max_e5_cos", "is_other_and_low_e5"])
            sigs.extend(["e5_cos", "e5_title_cos", "e5_desc_cos"])
        rel = [
            f"{s}_{sfx}"
            for s in sigs
            for sfx in ("diff_mean", "zscore", "margin_2nd", "diff_max", "rank_norm")
        ]
        return base + rel

    def _load_e5_encoder(self) -> Any:
        if not self.use_e5_embeddings:
            return None
        if self._e5_encoder is None:
            try:
                self._e5_encoder = _get_cached_e5_encoder(self.e5_model_name)
            except (ImportError, OSError, RuntimeError, ValueError) as exc:
                raise RuntimeError(f"E5 encoder {self.e5_model_name!r} unavailable: {exc}") from exc
        return self._e5_encoder

    def fit(self, chunks: list[Chunk], topics: list[Topic]) -> "TopicPairwiseFeaturizer":
        """Fit TF-IDF and SVD ONLY on training chunk texts and static syllabus descriptions."""
        chunk_docs = [_normalize_topic_text(c.text) for c in chunks]
        topic_docs = [build_topic_document(t, self.keywords_map) for t in topics]
        title_docs = [_normalize_topic_text(t.name) for t in topics]
        corpus = chunk_docs + topic_docs

        self._word_vec = TfidfVectorizer(
            token_pattern=r"(?u)\b\w+\b",
            ngram_range=(1, self.word_ngram_max),
            min_df=self.min_df,
            sublinear_tf=True,
        ).fit(corpus)
        self._char_vec = TfidfVectorizer(
            analyzer="char_wb",
            ngram_range=(self.char_ngram_min, self.char_ngram_max),
            min_df=self.min_df,
            sublinear_tf=True,
        ).fit(corpus)
        self._title_vec = TfidfVectorizer(
            token_pattern=r"(?u)\b\w+\b",
            ngram_range=(1, self.word_ngram_max),
            min_df=1,
            sublinear_tf=True,
        ).fit(chunk_docs + title_docs)

        word_mat = self._word_vec.transform(corpus)
        max_comp = max(1, min(self.svd_components, word_mat.shape[0] - 1, word_mat.shape[1] - 1))
        self._svd = TruncatedSVD(n_components=max_comp, random_state=self.seed).fit(word_mat)
        self._load_e5_encoder()
        self.feature_names_ = self._build_feature_names()
        return self

    def _collect_pairs(
        self,
        chunks: list[Chunk],
        topics_by_course: dict[int, list[Topic]],
        fallback_topics: list[Topic],
    ) -> tuple[list[tuple[Chunk, Topic]], list[tuple[int, int]], dict[int, Topic]]:
        pairs: list[tuple[Chunk, Topic]] = []
        group_slices: list[tuple[int, int]] = []
        unique_topics: dict[int, Topic] = {}
        for c in chunks:
            cands = topics_by_course.get(c.course_id) or fallback_topics
            start = len(pairs)
            for t in cands:
                pairs.append((c, t))
                unique_topics[t.topic_id] = t
            group_slices.append((start, len(pairs)))
        return pairs, group_slices, unique_topics

    def _compute_tfidf_svd_sims(
        self, chunk_norms: list[str], t_norms: list[str], t_titles: list[str]
    ) -> tuple[np.ndarray, np.ndarray, np.ndarray, np.ndarray]:
        assert self._word_vec is not None and self._char_vec is not None
        assert self._title_vec is not None and self._svd is not None
        c_word = self._word_vec.transform(chunk_norms)
        t_word = self._word_vec.transform(t_norms)
        c_char = self._char_vec.transform(chunk_norms)
        t_char = self._char_vec.transform(t_norms)
        c_title = self._title_vec.transform(chunk_norms)
        t_title = self._title_vec.transform(t_titles)
        c_svd = l2_normalize(self._svd.transform(c_word))
        t_svd = l2_normalize(self._svd.transform(t_word))
        return (
            (c_word @ t_word.T).toarray(),
            (c_char @ t_char.T).toarray(),
            (c_title @ t_title.T).toarray(),
            c_svd @ t_svd.T,
        )

    def transform_pairs(
        self,
        chunks: list[Chunk],
        topics_by_course: dict[int, list[Topic]],
        fallback_topics: list[Topic],
    ) -> tuple[np.ndarray, np.ndarray, list[tuple[Chunk, Topic]]]:
        """Build leak-free feature matrix X, candidate chunk group offsets, and (chunk, topic) pairs."""
        if self._word_vec is None or self._char_vec is None or self._title_vec is None or self._svd is None:
            raise RuntimeError("TopicPairwiseFeaturizer must be fitted before calling transform_pairs.")
        pairs, group_slices, unique_topics = self._collect_pairs(chunks, topics_by_course, fallback_topics)
        if not pairs:
            return np.zeros((0, len(self.feature_names_)), dtype=np.float64), np.zeros(0), []

        chunk_norms = [_normalize_topic_text(c.text) for c in chunks]
        topic_list = list(unique_topics.values())
        t_idx = {t.topic_id: i for i, t in enumerate(topic_list)}
        t_norms = [build_topic_document(t, self.keywords_map) for t in topic_list]
        t_titles = [_normalize_topic_text(t.name) for t in topic_list]
        t_descs = [_normalize_topic_text(f"{t.name}: {t.description}") for t in topic_list]

        w_sim, ch_sim, ti_sim, sv_sim = self._compute_tfidf_svd_sims(chunk_norms, t_norms, t_titles)
        e5_sims = self._encode_e5_sims(chunk_norms, t_norms, t_titles, t_descs)
        rows = self._assemble_rows(
            chunks,
            chunk_norms,
            topics_by_course,
            fallback_topics,
            t_idx,
            t_norms,
            w_sim,
            ch_sim,
            ti_sim,
            sv_sim,
            e5_sims,
        )
        chunk_group_ids = np.array([i for i, (s, e) in enumerate(group_slices) for _ in range(s, e)])
        return np.asarray(rows, dtype=np.float64), chunk_group_ids, pairs

    def _encode_e5_sims(
        self, chunk_norms: list[str], t_norms: list[str], t_titles: list[str], t_descs: list[str]
    ) -> tuple[np.ndarray, np.ndarray, np.ndarray] | None:
        encoder = self._load_e5_encoder()
        if encoder is None:
            return None
        batch_sz = int(getattr(self, "e5_batch_size", 32))
        c_emb = _encode_passages_batched(encoder, chunk_norms, batch_sz)
        t_emb = _encode_cached_topic_queries(self.e5_model_name, tuple(t_norms))
        title_emb = _encode_cached_topic_queries(self.e5_model_name, tuple(t_titles))
        desc_emb = _encode_cached_topic_queries(self.e5_model_name, tuple(t_descs))
        return (
            np.asarray(c_emb @ t_emb.T, dtype=np.float64),
            np.asarray(c_emb @ title_emb.T, dtype=np.float64),
            np.asarray(c_emb @ desc_emb.T, dtype=np.float64),
        )

    def _append_e5_fields(
        self,
        raw_group: list[list[float]],
        cands: list[Topic],
        t_idx: dict[int, int],
        ci: int,
        e5_sims: tuple[np.ndarray, np.ndarray, np.ndarray],
    ) -> None:
        e5_doc_sim, e5_title_sim, e5_desc_sim = e5_sims
        dom_e5 = [
            float(e5_doc_sim[ci, t_idx[t.topic_id]]) for t in cands if t.name.strip().lower() != "other"
        ]
        dmax_e5 = max(dom_e5, default=0.0)
        low_e5 = max(0.0, 0.85 - dmax_e5)
        for row, t in zip(raw_group, cands, strict=True):
            j = t_idx[t.topic_id]
            is_other = row[10]
            row.extend(
                [
                    float(e5_doc_sim[ci, j]),
                    float(e5_title_sim[ci, j]),
                    float(e5_desc_sim[ci, j]),
                    dmax_e5,
                    is_other * low_e5,
                ]
            )

    def _score_base_rows(
        self,
        ci: int,
        c_norm: str,
        cands: list[Topic],
        t_idx: dict[int, int],
        t_norms: list[str],
        sims: tuple[np.ndarray, np.ndarray, np.ndarray, np.ndarray, Any],
    ) -> tuple[list[list[float]], float, float]:
        w_sim, ch_sim, ti_sim, sv_sim, _ = sims
        c_tok_list = _tokenize_content(c_norm)
        c_toks, c_bgs = set(c_tok_list), _bigrams(c_tok_list)
        log_words = math.log1p(len(c_norm.split()))
        other_cue, short_flag = _compute_other_indicator_scores(c_norm)
        raw_group: list[list[float]] = []
        domain_w: list[float] = []
        domain_kw: list[float] = []
        for t in cands:
            j = t_idx[t.topic_id]
            kws = self.keywords_map.get(t.name.strip().lower(), [])
            ov, prec, trec, bgr, kwr, phr = _compute_lexical_metrics(
                c_norm, c_toks, c_bgs, t, t_norms[j], kws
            )
            is_other = 1.0 if t.name.strip().lower() == "other" else 0.0
            wv = float(w_sim[ci, j])
            if is_other == 0.0:
                domain_w.append(wv)
                domain_kw.append(kwr)
            raw_group.append(
                [
                    wv,
                    float(ch_sim[ci, j]),
                    float(ti_sim[ci, j]),
                    float(sv_sim[ci, j]),
                    ov,
                    kwr,
                    prec,
                    trec,
                    bgr,
                    phr,
                    is_other,
                    log_words,
                    0.0,
                    0.0,
                    0.0,
                    other_cue,
                    is_other * other_cue,
                    is_other * short_flag,
                    (1.0 - is_other) * other_cue,
                ]
            )
        return raw_group, max(domain_w, default=0.0), max(domain_kw, default=0.0)

    def _build_chunk_group_rows(
        self,
        ci: int,
        chunk: Chunk,
        c_norm: str,
        topics_by_course: dict[int, list[Topic]],
        fallback_topics: list[Topic],
        t_idx: dict[int, int],
        t_norms: list[str],
        sims: tuple[np.ndarray, np.ndarray, np.ndarray, np.ndarray, Any],
    ) -> list[list[float]]:
        cands = topics_by_course.get(chunk.course_id) or fallback_topics
        raw_group, dmax_w, dmax_kw = self._score_base_rows(ci, c_norm, cands, t_idx, t_norms, sims)
        for row in raw_group:
            row[12], row[13] = dmax_w, dmax_kw
            row[14] = row[10] * (1.0 - min(1.0, dmax_w * 5.0))
        e5_sims = sims[4]
        if e5_sims is not None:
            self._append_e5_fields(raw_group, cands, t_idx, ci, e5_sims)
        sig_indices = [0, 1, 2, 3, 4, 5] + ([19, 20, 21] if e5_sims is not None else [])
        return _append_relative_features(raw_group, sig_indices, len(cands))

    def _assemble_rows(
        self,
        chunks: list[Chunk],
        chunk_norms: list[str],
        topics_by_course: dict[int, list[Topic]],
        fallback_topics: list[Topic],
        t_idx: dict[int, int],
        t_norms: list[str],
        w_sim: np.ndarray,
        ch_sim: np.ndarray,
        ti_sim: np.ndarray,
        sv_sim: np.ndarray,
        e5_sims: tuple[np.ndarray, np.ndarray, np.ndarray] | None,
    ) -> list[list[float]]:
        all_rows: list[list[float]] = []
        sims = (w_sim, ch_sim, ti_sim, sv_sim, e5_sims)
        for ci, chunk in enumerate(chunks):
            all_rows.extend(
                self._build_chunk_group_rows(
                    ci, chunk, chunk_norms[ci], topics_by_course, fallback_topics, t_idx, t_norms, sims
                )
            )
        return all_rows
