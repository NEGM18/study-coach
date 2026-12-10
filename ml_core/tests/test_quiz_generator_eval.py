"""Acceptance coverage for quiz-generator fixture evaluation."""

import json
from pathlib import Path

import pytest

from evals.quiz_generator import QuizCase, evaluate_quiz_output

CASE_ID = "mixed-example"
QUESTION = {
    "topic_id": 1,
    "stem": "ما الغرض من SQL في المثال؟",
    "choices": ["التحكم في الشبكة", "  إدارةُ البيانات  SQL ", "رسم الصور"],
    "answer_index": 1,
}


@pytest.fixture
def cases() -> dict[str, QuizCase]:
    return {
        CASE_ID: QuizCase(
            topic_id=1,
            excerpt="SQL يساعد في إدارة البيانات.",
            prompt="اسأل عن الغرض من SQL.",
            accepted_answers=["ادارة البيانات sql"],
        )
    }


def test_accepts_indexed_answer_after_arabic_and_latin_normalization(cases: dict[str, QuizCase]) -> None:
    assert evaluate_quiz_output(cases, {CASE_ID: QUESTION}) == {}


@pytest.mark.parametrize(
    ("expected", "variant"),
    [
        ("It must be sorted.", "It must be sorted"),
        ("تمييز كل صف عن بقية الصفوف", "تمييز كل صف عن بقية الصفوف."),
        ("الانتقال إلى العقدة التالية", "الانتقال الى العقده التاليه"),
    ],
    ids=["english-punctuation", "arabic-punctuation", "arabic-letter-variants"],
)
def test_accepts_scoring_variants(cases: dict[str, QuizCase], expected: str, variant: str) -> None:
    cases[CASE_ID]["accepted_answers"] = [expected]
    question = QUESTION | {"choices": ["رسم الصور", variant]}

    assert evaluate_quiz_output(cases, {CASE_ID: question}) == {}


def test_rejects_two_choices_that_are_accepted_answer_aliases(cases: dict[str, QuizCase]) -> None:
    cases[CASE_ID]["accepted_answers"].append("تنظيم البيانات")
    question = QUESTION | {"choices": ["تنظيم البيانات", "إدارة البيانات SQL", "رسم الصور"]}

    problems = evaluate_quiz_output(cases, {CASE_ID: question})

    assert "choices must contain exactly one accepted answer" in problems[CASE_ID]


def test_rejects_two_choices_with_same_normalized_answer(cases: dict[str, QuizCase]) -> None:
    expected = "الانتقال إلى العقدة التالية"
    cases[CASE_ID]["accepted_answers"] = [expected]
    question = QUESTION | {"choices": ["رسم الصور", expected, "الانتقال الى العقده التاليه."]}

    assert evaluate_quiz_output(cases, {CASE_ID: question}) == {
        CASE_ID: ["choices must contain exactly one accepted answer"]
    }


@pytest.mark.parametrize(
    "changes",
    [
        {"topic_id": 2},
        {"topic_id": True},
        {"topic_id": 1.0},
        {"stem": "   "},
        {"choices": ["ادارة البيانات sql"]},
        {"choices": ["ادارة البيانات sql", "  "], "answer_index": 0},
        {"choices": ["ادارة البيانات sql", "ادارة البيانات sql"]},
        {"answer_index": -1},
        {"answer_index": 3},
        {"answer_index": True},
        {"answer_index": 1.0},
        {"answer_index": 0},
    ],
    ids=[
        "wrong-topic",
        "boolean-topic",
        "float-topic",
        "blank-stem",
        "too-few-choices",
        "blank-choice",
        "duplicate-choices",
        "negative-index",
        "out-of-range-index",
        "boolean-index",
        "float-index",
        "correct-option-exists-but-indexed-answer-is-wrong",
    ],
)
def test_rejects_invalid_question_fields(cases: dict[str, QuizCase], changes: dict[str, object]) -> None:
    problems = evaluate_quiz_output(cases, {CASE_ID: QUESTION | changes})

    assert list(problems) == [CASE_ID]
    assert problems[CASE_ID]


def test_flags_missing_and_unknown_cases(cases: dict[str, QuizCase]) -> None:
    problems = evaluate_quiz_output(cases, {"unexpected": QUESTION})

    assert problems.keys() == {CASE_ID, "unexpected"}
    assert all(problems.values())


def test_rejects_nonobject_question(cases: dict[str, QuizCase]) -> None:
    assert evaluate_quiz_output(cases, {CASE_ID: []})[CASE_ID]


@pytest.mark.parametrize("output", [None, [], "question"], ids=["null", "list", "string"])
def test_invalid_top_level_raises(cases: dict[str, QuizCase], output: object) -> None:
    with pytest.raises(ValueError):
        evaluate_quiz_output(cases, output)


def test_example_outputs_pass_all_committed_cases() -> None:
    fixtures = Path(__file__).resolve().parents[2] / "evals" / "fixtures"
    raw_cases = json.loads((fixtures / "quiz_cases.json").read_text(encoding="utf-8"))
    output = json.loads((fixtures / "quiz_example_outputs.json").read_text(encoding="utf-8"))
    cases = {case_id: QuizCase(**case) for case_id, case in raw_cases.items()}

    assert cases
    assert evaluate_quiz_output(cases, output) == {}


def test_generate_scores_the_real_generator_on_each_case(monkeypatch: pytest.MonkeyPatch) -> None:
    from evals import quiz_generator as quiz_eval
    from services.worker import quiz_generator

    seen = []

    def fake_generate(chunk, *, prompt=None):  # noqa: ANN001, ANN202
        seen.append((chunk.chunk_id, chunk.lang, chunk.topic_id, prompt))
        if chunk.chunk_id == "fails":
            raise quiz_generator.QuizGenerationError("Gemini quiz output must be a JSON object")
        return {"topic_id": chunk.topic_id, "stem": "?", "choices": ["a", "b"], "answer_index": 0}

    monkeypatch.setattr(quiz_generator, "generate_quiz_question", fake_generate)
    cases = {
        "ok": QuizCase(topic_id=1, excerpt="SQL يساعد", prompt="p", accepted_answers=["a"]),
        "fails": QuizCase(topic_id=2, excerpt="Sorted input", prompt="q", accepted_answers=["a"]),
    }
    outputs = quiz_eval.generate_outputs(cases)
    assert seen == [("ok", "mixed", 1, "p"), ("fails", "en", 2, "q")]
    assert outputs["fails"] == {"error": "Gemini quiz output must be a JSON object"}
    failed = quiz_eval.evaluate_quiz_output(cases, outputs)
    assert failed == {"fails": ["generation failed: Gemini quiz output must be a JSON object"]}
