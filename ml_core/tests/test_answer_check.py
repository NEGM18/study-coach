"""Self-consistency check of quiz answer keys (gap F18), with a fake model in place of Gemini."""

import pytest

from services.worker import answer_check
from services.worker.answer_check import (
    AnswerCheckSettings,
    KeyCheckFailed,
    answer_check_settings,
    check_answer_key,
    choice_order,
)
from services.worker.gemini import GeminiError
from services.worker.quiz_generator import QuizQuestion

QUESTION = QuizQuestion(
    topic_id=1, stem="Which state can run?", choices=["Ready", "Blocked", "New", "Done"], answer_index=0
)
THREE = AnswerCheckSettings(samples=3, min_agreement=0.6, temperature=0.7)


def fake_model(answers: list[str | None]):  # noqa: ANN201
    """Answers with the given choice text per sample, wherever the shuffle put it."""
    calls = iter(answers)

    def ask(stem: str, choices: list[str], excerpt: str, temperature: float) -> int | None:
        text = next(calls)
        if text == "error":
            raise GeminiError("timeout")
        return None if text is None else choices.index(text)

    return ask


def test_all_samples_agree_keeps_the_question_at_1() -> None:
    assert check_answer_key(QUESTION, "excerpt", THREE, fake_model(["Ready"] * 3)) == 1.0


def test_two_of_three_keeps_the_question_at_0_667() -> None:
    assert check_answer_key(QUESTION, "excerpt", THREE, fake_model(["Ready", "New", "Ready"])) == 0.667


@pytest.mark.parametrize(
    "answers",
    [["Blocked", "Blocked", "Ready"], ["Ready", "Blocked", "New"], ["Ready", None, None]],
)
def test_disagreement_drops_the_question(answers: list[str | None]) -> None:
    with pytest.raises(KeyCheckFailed):
        check_answer_key(QUESTION, "excerpt", THREE, fake_model(answers))


def test_a_failed_sample_is_left_out() -> None:
    assert check_answer_key(QUESTION, "excerpt", THREE, fake_model(["Ready", "error", "Ready"])) == 1.0


def test_every_sample_failing_leaves_the_question_unchecked() -> None:
    assert check_answer_key(QUESTION, "excerpt", THREE, fake_model(["error"] * 3)) is None


def test_samples_0_turns_the_check_off() -> None:
    off = AnswerCheckSettings(samples=0, min_agreement=0.6, temperature=0.7)
    assert check_answer_key(QUESTION, "excerpt", off, fake_model([])) is None


def test_samples_never_see_the_key_and_get_new_orders() -> None:
    seen: list[list[str]] = []

    def ask(stem: str, choices: list[str], excerpt: str, temperature: float) -> int | None:
        seen.append(choices)
        assert temperature == 0.7
        return choices.index("Ready")

    check_answer_key(QUESTION, "excerpt", AnswerCheckSettings(5, 0.6, 0.7), ask)
    assert seen[0] == QUESTION["choices"]
    assert all(sorted(c) == sorted(QUESTION["choices"]) for c in seen)
    assert len({tuple(c) for c in seen}) > 1


def test_choice_order_is_fixed_per_sample() -> None:
    assert choice_order(4, 0) == [0, 1, 2, 3]
    assert choice_order(4, 2) == choice_order(4, 2)
    assert sorted(choice_order(4, 3)) == [0, 1, 2, 3]


def test_settings_come_from_the_worker_yaml_and_are_clamped() -> None:
    assert answer_check_settings({}) == AnswerCheckSettings(0, 0.6, 0.7)
    got = answer_check_settings({"answer_check_samples": 3, "answer_check_min_agreement": 0.1})
    assert got == AnswerCheckSettings(3, 0.5, 0.7)


def test_gemini_sampler_rejects_an_out_of_range_index(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setattr(answer_check, "generate_json", lambda **_: {"answer_index": 9})
    assert answer_check.gemini_sampler("?", ["a", "b"], "excerpt", 0.7) is None
    monkeypatch.setattr(answer_check, "generate_json", lambda **_: {"answer_index": 1})
    assert answer_check.gemini_sampler("?", ["a", "b"], "excerpt", 0.7) == 1
