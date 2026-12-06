"""Unit tests for leak-free Model C pairwise feature engineering."""

import numpy as np
import pytest

from ml_core.schemas import Chunk, Topic
from ml_core.topics.features import TopicPairwiseFeaturizer, build_topic_document, extract_keywords_map


def _sample_topics() -> list[Topic]:
    return [
        Topic(401, 4, "Embedded Systems Introduction", "Microcontroller architecture IoT RTOS"),
        Topic(402, 4, "AVR ATmega32 Memory", "Flash EEPROM SRAM Harvard registers"),
        Topic(403, 4, "other", "Course outline grading logistics title slide"),
    ]


def _sample_train_chunks() -> list[Chunk]:
    return [
        Chunk("c1", 4, 401, "An embedded system integrates a microcontroller and RTOS."),
        Chunk("c2", 4, 402, "ATmega32 has Flash program memory, SRAM, and EEPROM."),
        Chunk("c3", 4, 403, "Lecture outline and grading policy for the semester."),
    ]


def test_featurizer_fit_on_train_only_invariance() -> None:
    """Verify val/test text never leaks into fitted TF-IDF or SVD parameters."""
    topics = _sample_topics()
    train = _sample_train_chunks()
    kw_map = extract_keywords_map({"keywords": {"AVR ATmega32 Memory": ["atmega32", "sram"]}})

    f1 = TopicPairwiseFeaturizer(svd_components=4, keywords_map=kw_map).fit(train, topics)
    f2 = TopicPairwiseFeaturizer(svd_components=4, keywords_map=kw_map).fit(train, topics)

    eval_chunk = [Chunk("eval1", 4, 499, "ATmega32 SRAM memory access via flash instructions")]
    other_eval = [Chunk("eval2", 4, 599, "Completely unseen token xyzzy12345")]
    by_c = {4: topics}

    x1, g1, p1 = f1.transform_pairs(eval_chunk, by_c, topics)
    x2, g2, p2 = f2.transform_pairs(eval_chunk + other_eval, by_c, topics)

    assert x1.shape == (3, len(f1.feature_names_))
    assert list(g1) == [0, 0, 0]
    assert len(p1) == 3
    # Identical fit must give identical values on eval_chunk regardless of sibling eval chunks
    np.testing.assert_allclose(x1, x2[:3], atol=1e-7)
    assert f1._word_vec.vocabulary_ == f2._word_vec.vocabulary_
    assert "xyzzy12345" not in f1._word_vec.vocabulary_
    assert list(g2) == [0, 0, 0, 1, 1, 1]
    assert len(p2) == 6


def test_featurizer_feature_names_exclude_ids_and_metadata() -> None:
    """Ensure zero topic_id, lecture_id, label_source, or path names appear as features."""
    topics = _sample_topics()
    feat = TopicPairwiseFeaturizer(svd_components=4).fit(_sample_train_chunks(), topics)
    forbidden = ("topic_id", "lecture_id", "predicted_topic", "label_source", "file_name", "path")
    for name in feat.feature_names_:
        assert all(tok not in name.lower() for tok in forbidden), f"Leaky feature name: {name}"


def test_build_topic_document_uses_shared_normalization() -> None:
    t = Topic(1, 4, "AVR ATmega32", "Flash memory — ١٢٨ KB")
    doc = build_topic_document(t, {"avr atmega32": ["EEPROM"]})
    assert "128" in doc
    assert "eeprom" in doc
    assert doc == doc.lower()


def test_featurizer_raises_before_fit() -> None:
    feat = TopicPairwiseFeaturizer()
    with pytest.raises(RuntimeError, match="must be fitted"):
        feat.transform_pairs(_sample_train_chunks(), {}, _sample_topics())


def test_e5_prefixes_batching_and_getstate_exclude_encoder(monkeypatch: pytest.MonkeyPatch) -> None:
    """Verify 'passage: ' / 'query: ' E5 formatting, normalization, batching, and compact pickling."""
    from ml_core.topics import features

    seen_calls: list[tuple[list[str], int, bool]] = []

    class FakeEncoder:
        def encode(
            self,
            texts: list[str],
            batch_size: int = 32,
            show_progress_bar: bool = False,
            normalize_embeddings: bool = True,
        ) -> np.ndarray:
            del show_progress_bar
            seen_calls.append((list(texts), batch_size, normalize_embeddings))
            return np.ones((len(texts), 4), dtype=np.float64) * 0.5

    features._get_cached_e5_encoder.cache_clear()
    features._encode_cached_topic_queries.cache_clear()
    monkeypatch.setattr(features, "_get_cached_e5_encoder", lambda _name: FakeEncoder())

    topics = _sample_topics()
    train = _sample_train_chunks()
    feat = TopicPairwiseFeaturizer(svd_components=4, use_e5_embeddings=True, e5_batch_size=32).fit(
        train, topics
    )
    x_mat, _, _ = feat.transform_pairs(train, {4: topics}, topics)
    assert x_mat.shape == (len(train) * len(topics), len(feat.feature_names_))
    assert "e5_cos" in feat.feature_names_ and "e5_title_cos" in feat.feature_names_
    assert feat.__getstate__()["_e5_encoder"] is None

    passage_calls = [c for c in seen_calls if c[0][0].startswith("passage: ")]
    query_calls = [c for c in seen_calls if c[0][0].startswith("query: ")]
    assert passage_calls and passage_calls[0][1] == 32 and passage_calls[0][2] is True
    assert query_calls and query_calls[0][2] is True
    features._encode_cached_topic_queries.cache_clear()


def test_word_boundary_keywords_and_ligature_unfolding() -> None:
    """Verify word-boundary keyword matching and PDF ligature unfolding in featurizer."""
    from ml_core.topics.features import _has_keyword_match, _normalize_topic_text

    assert _has_keyword_match("a clean software solution", "io") is False
    assert _has_keyword_match("digital io port", "io") is True
    assert _normalize_topic_text("software speci\ufb01cation and ﬂow") == "software specification and flow"

    topics = [
        Topic(1, 5, "IO Port", "io"),
        Topic(2, 5, "Specs", "specification"),
        Topic(3, 5, "other", "course outline"),
    ]
    kw_map = {"io port": ["io"], "specs": ["specification"]}
    train = [
        Chunk("t1", 5, 501, "io port register interface"),
        Chunk("t2", 5, 502, "formal specification document"),
        Chunk("t3", 5, 503, "syllabus outline"),
    ]
    feat = TopicPairwiseFeaturizer(svd_components=4, keywords_map=kw_map).fit(train, topics)
    kw_idx = feat.feature_names_.index("keyword_hit_ratio")

    probes = [
        Chunk("p1", 5, 504, "A clean solution architecture"),
        Chunk("p2", 5, 505, "A formal speci\ufb01cation document"),
    ]
    x_mat, _, pairs = feat.transform_pairs(probes, {5: topics}, topics)
    by_pair = {(c.chunk_id, t.topic_id): float(x_mat[i, kw_idx]) for i, (c, t) in enumerate(pairs)}
    assert by_pair[("p1", 1)] == pytest.approx(0.0)
    assert by_pair[("p2", 2)] == pytest.approx(1.0)
