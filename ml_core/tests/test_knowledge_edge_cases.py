"""Edge-case unit tests for predict_mastery (W2-11, issue #45).

The exact-formula assertions are pinned to the stub (`predict_mastery_stub`). The same six
cases then run through the public `predict_mastery()` with a trained v1 fixture selected,
checking the contract and that the v1 model really scored. Six cases are required by the spec:

    1. 0 attempts (empty history)
    2. 1 attempt on the topic
    3. unseen topic (history only contains other topics)
    4. 1,000+ history attempts
    5. all-correct history
    6. all-wrong history

We also test that the stub is monotone in evidence (more correct answers → higher
prediction than more wrong answers on the same topic).
"""

import json
import pickle
from collections.abc import Iterator
from pathlib import Path
from unittest.mock import patch

import pandas as pd
import pytest
import yaml
from sklearn.ensemble import HistGradientBoostingClassifier

from ml_core.knowledge import v1
from ml_core.knowledge.features import build_features
from ml_core.knowledge.predict import predict_mastery, predict_mastery_stub
from ml_core.schemas import Attempt

# ---------------------------------------------------------------------------
# Shared helpers
# ---------------------------------------------------------------------------


def make_attempt(order: int, topic: int, correct: bool, question: int = 1) -> Attempt:
    return Attempt(
        user_id="u_test",
        topic_id=topic,
        question_id=question,
        attempt_order=order,
        is_correct=correct,
    )


def many_attempts(n: int, topic: int, correct: bool) -> list[Attempt]:
    return [make_attempt(i, topic, correct, question=i) for i in range(1, n + 1)]


# ---------------------------------------------------------------------------
# Edge-case 1: 0 attempts (empty history)
# ---------------------------------------------------------------------------


def test_predict_mastery_zero_attempts_returns_valid_probability() -> None:
    """With no history, the stub returns the prior (0.5); always in [0, 1]."""
    p = predict_mastery_stub([], topic_id=7)
    assert 0.0 <= p <= 1.0, f"Expected probability in [0,1], got {p}"
    assert p == pytest.approx(0.5), "Stub prior should be 0.5 with no evidence"


# ---------------------------------------------------------------------------
# Edge-case 2: exactly 1 attempt on the topic
# ---------------------------------------------------------------------------


def test_predict_mastery_one_correct_attempt_returns_valid_probability() -> None:
    history = [make_attempt(1, topic=7, correct=True)]
    p = predict_mastery_stub(history, topic_id=7)
    assert 0.0 <= p <= 1.0, f"Expected probability in [0,1], got {p}"
    # With 1 correct + 2 pseudo-answers (PRIOR_STRENGTH=2, PRIOR_MEAN=0.5):
    # (1 + 2*0.5) / (1 + 2) = 2/3 ≈ 0.667
    assert p == pytest.approx(2 / 3), "Expected smoothed rate (1+1)/(1+2) = 2/3"


def test_predict_mastery_one_wrong_attempt_returns_valid_probability() -> None:
    history = [make_attempt(1, topic=7, correct=False)]
    p = predict_mastery_stub(history, topic_id=7)
    assert 0.0 <= p <= 1.0, f"Expected probability in [0,1], got {p}"
    # (0 + 2*0.5) / (1 + 2) = 1/3 ≈ 0.333
    assert p == pytest.approx(1 / 3), "Expected smoothed rate (0+1)/(1+2) = 1/3"


# ---------------------------------------------------------------------------
# Edge-case 3: unseen topic (all history on a different topic)
# ---------------------------------------------------------------------------


def test_predict_mastery_unseen_topic_returns_prior() -> None:
    """When no history is on the queried topic, return the stub prior."""
    history = [
        make_attempt(1, topic=99, correct=True),
        make_attempt(2, topic=99, correct=True),
        make_attempt(3, topic=99, correct=False),
    ]
    p = predict_mastery_stub(history, topic_id=7)  # topic 7 never seen
    assert 0.0 <= p <= 1.0, f"Expected probability in [0,1], got {p}"
    assert p == pytest.approx(0.5), "Stub prior should be 0.5 for an unseen topic"


# ---------------------------------------------------------------------------
# Edge-case 4: 1,000+ history attempts
# ---------------------------------------------------------------------------


def test_predict_mastery_long_history_stays_in_range() -> None:
    """With 1,200 attempts on the topic, result stays in [0, 1] and is well-defined."""
    history = many_attempts(600, topic=7, correct=True) + many_attempts(600, topic=7, correct=False)
    p = predict_mastery_stub(history, topic_id=7)
    assert 0.0 <= p <= 1.0, f"Expected probability in [0,1], got {p}"
    # 600 correct out of 1200 → smoothed rate ≈ 0.5 (prior washes out quickly)
    assert p == pytest.approx(0.5, abs=0.01)


# ---------------------------------------------------------------------------
# Edge-case 5: all-correct history
# ---------------------------------------------------------------------------


def test_predict_mastery_all_correct_returns_high_probability() -> None:
    """All-correct history should produce a probability > 0.5."""
    history = many_attempts(50, topic=7, correct=True)
    p = predict_mastery_stub(history, topic_id=7)
    assert 0.0 <= p <= 1.0, f"Expected probability in [0,1], got {p}"
    assert p > 0.5, f"All-correct history should give p > 0.5; got {p}"
    # Exact: (50 + 1) / (50 + 2) = 51/52 ≈ 0.981
    assert p == pytest.approx(51 / 52, abs=1e-6)


# ---------------------------------------------------------------------------
# Edge-case 6: all-wrong history
# ---------------------------------------------------------------------------


def test_predict_mastery_all_wrong_returns_low_probability() -> None:
    """All-wrong history should produce a probability < 0.5."""
    history = many_attempts(50, topic=7, correct=False)
    p = predict_mastery_stub(history, topic_id=7)
    assert 0.0 <= p <= 1.0, f"Expected probability in [0,1], got {p}"
    assert p < 0.5, f"All-wrong history should give p < 0.5; got {p}"
    # Exact: (0 + 1) / (50 + 2) = 1/52 ≈ 0.019
    assert p == pytest.approx(1 / 52, abs=1e-6)


# ---------------------------------------------------------------------------
# Monotone evidence (extra sanity)
# ---------------------------------------------------------------------------


def test_predict_mastery_more_correct_gives_higher_estimate() -> None:
    """More correct answers on a topic → higher prediction than more wrong answers."""
    history_good = many_attempts(20, topic=7, correct=True)
    history_bad = many_attempts(20, topic=7, correct=False)
    p_good = predict_mastery_stub(history_good, topic_id=7)
    p_bad = predict_mastery_stub(history_bad, topic_id=7)
    assert 0.0 <= p_good <= 1.0
    assert 0.0 <= p_bad <= 1.0
    assert p_good > p_bad, f"Expected p_good ({p_good:.4f}) > p_bad ({p_bad:.4f})"


# ---------------------------------------------------------------------------
# The six cases through predict_mastery() with a trained v1 selected
# ---------------------------------------------------------------------------

EDGE_CASES = {
    "zero_attempts": ([], 7),
    "one_attempt": ([make_attempt(1, topic=7, correct=True)], 7),
    "unseen_topic": ([make_attempt(i, topic=99, correct=i % 2 == 0) for i in range(1, 4)], 7),
    "long_history": (many_attempts(600, 7, True) + many_attempts(600, 7, False), 7),
    "all_correct": (many_attempts(50, 7, True), 7),
    "all_wrong": (many_attempts(50, 7, False), 7),
}


@pytest.fixture
def trained_v1(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> Iterator[HistGradientBoostingClassifier]:
    """A small v1 bundle trained on the same four inputs as knowledge_model_v1."""
    rows = []
    for correct in range(0, 12):
        for wrong in range(0, 12):
            history = many_attempts(correct, 7, True) + [
                make_attempt(correct + i, 7, False) for i in range(1, wrong + 1)
            ]
            rows.append(build_features(history, 7) | {"label": int(correct > wrong)})
    frame = pd.DataFrame(rows)
    features = ["prior_correct", "prior_wrong", "answers_since_last_on_topic", "topic_correct_rate"]
    model = HistGradientBoostingClassifier(max_iter=30, random_state=42).fit(frame[features], frame["label"])
    (tmp_path / "model.pkl").write_bytes(pickle.dumps(model))
    (tmp_path / "features.json").write_text(json.dumps(features), encoding="utf-8")
    config = tmp_path / "predict.yaml"
    config.write_text(yaml.safe_dump({"model_path": "model.pkl"}), encoding="utf-8")
    monkeypatch.setenv("KNOWLEDGE_MODEL_VERSION", "v1")
    monkeypatch.setenv("KNOWLEDGE_MODEL_CONFIG", str(config))
    v1._load_bundle.cache_clear()
    # Yield the cached copy predict_mastery() will score, so a spy on it sees every call.
    yield v1._load_bundle(config.absolute()).model
    v1._load_bundle.cache_clear()


@pytest.mark.parametrize("case", EDGE_CASES)
def test_v1_edge_cases_return_the_model_probability(
    trained_v1: HistGradientBoostingClassifier, case: str
) -> None:
    history, topic_id = EDGE_CASES[case]
    with patch.object(trained_v1, "predict_proba", wraps=trained_v1.predict_proba) as scored:
        p = predict_mastery(history, topic_id)

    assert 0.0 <= p <= 1.0
    if not history:
        assert p == pytest.approx(0.5)  # contract: empty history returns the prior
        scored.assert_not_called()
        return
    scored.assert_called_once()  # the v1 model scored; the stub did not answer
    row = pd.DataFrame([build_features(history, topic_id)], columns=trained_v1.feature_names_in_)
    assert p == pytest.approx(float(trained_v1.predict_proba(row)[0, 1]))


def test_v1_orders_all_correct_above_all_wrong(trained_v1: HistGradientBoostingClassifier) -> None:
    good = predict_mastery(*EDGE_CASES["all_correct"])
    bad = predict_mastery(*EDGE_CASES["all_wrong"])

    assert good > bad
