"""Offline coverage for the Gemini quiz question adapter."""

import io
import json
from dataclasses import replace
from pathlib import Path
from unittest.mock import Mock
from urllib.error import HTTPError, URLError
from urllib.parse import urlsplit
from urllib.request import Request

import pytest

from evals.quiz_generator import QuizCase, evaluate_quiz_output
from ml_core.schemas import Chunk, Lang
from services.worker.quiz_generator import QuizGenerationError, QuizQuestion, generate_quiz_question

CHUNK = Chunk("chunk-1", 10, 1, "A tuple is immutable.", lang="en", topic_id=101)
QUESTION = {"stem": "Which collection is immutable?", "choices": ["A list", "A tuple"], "answer_index": 1}
API_KEY = "test-only-key"
URLOPEN = "services.worker.gemini.urllib.request.urlopen"


@pytest.fixture(autouse=True)
def network_guard(monkeypatch: pytest.MonkeyPatch) -> Mock:
    monkeypatch.setenv("GEMINI_API_KEY", API_KEY)
    monkeypatch.delenv("GEMINI_MODEL", raising=False)
    network = Mock(side_effect=AssertionError("Live Gemini calls are not allowed in these tests"))
    monkeypatch.setattr(URLOPEN, network)
    return network


def _completion(
    question: dict[str, object], *, finish_reason: str = "STOP", include_thought: bool = False
) -> dict[str, object]:
    parts: list[dict[str, object]] = []
    if include_thought:
        parts.append({"thought": True, "text": "Internal reasoning should not be parsed as the answer"})
    parts.append({"text": json.dumps(question)})
    return {"candidates": [{"finishReason": finish_reason, "content": {"parts": parts}}]}


def _response(payload: dict[str, object]) -> io.BytesIO:
    return io.BytesIO(json.dumps(payload).encode("utf-8"))


def _request_payload(req: Request, expected_model: str) -> dict[str, object]:
    assert req.get_method() == "POST"
    url = urlsplit(req.full_url)
    assert url.scheme == "https"
    assert url.hostname == "generativelanguage.googleapis.com"
    assert url.path.endswith(f"/models/{expected_model}:generateContent")
    assert not url.query
    headers = {key.lower(): value for key, value in req.header_items()}
    assert headers["x-goog-api-key"] == API_KEY
    assert headers["content-type"] == "application/json"
    assert req.data is not None
    assert API_KEY.encode() not in req.data
    return json.loads(req.data)


def _source_payload(payload: dict) -> dict[str, str]:
    return json.loads(payload["contents"][0]["parts"][0]["text"])


def test_generated_questions_pass_all_three_eval_fixtures(network_guard: Mock) -> None:
    fixtures = Path(__file__).resolve().parents[2] / "evals/fixtures"
    raw_cases = json.loads((fixtures / "quiz_cases.json").read_text(encoding="utf-8"))
    examples = json.loads((fixtures / "quiz_example_outputs.json").read_text(encoding="utf-8"))
    cases = {case_id: QuizCase(**case) for case_id, case in raw_cases.items()}
    assert len(cases) == 3
    network_guard.side_effect = [
        _response(_completion(examples[case_id] | {"topic_id": 999}, include_thought=True))
        for case_id in cases
    ]

    generated: dict[str, QuizQuestion] = {}
    for case_id, case in cases.items():
        lang: Lang = "en" if case_id.startswith("en_") else "ar"
        chunk = replace(CHUNK, text=case["excerpt"], lang=lang, topic_id=case["topic_id"])
        generated[case_id] = generate_quiz_question(chunk, prompt=case["prompt"])

        payload = _request_payload(network_guard.call_args.args[0], "gemini-3.5-flash-lite")
        assert _source_payload(payload) == {
            "excerpt": case["excerpt"],
            "language": lang,
            "focus": case["prompt"],
        }
        assert payload["systemInstruction"]
        assert "accepted_answers" not in json.dumps(payload)
        config = payload["generationConfig"]
        assert config["responseMimeType"] == "application/json"
        assert config["maxOutputTokens"] > 0
        schema = config["responseJsonSchema"]
        assert set(schema["required"]) == {"stem", "choices", "answer_index"}
        assert not {"default", "const", "examples"} & schema["properties"]["answer_index"].keys()

    assert generated == examples
    assert evaluate_quiz_output(cases, generated) == {}
    assert network_guard.call_count == 3


def test_respects_model_override_and_omits_unprovided_focus(
    network_guard: Mock, monkeypatch: pytest.MonkeyPatch
) -> None:
    monkeypatch.setenv("GEMINI_MODEL", "test-quiz-model")
    network_guard.side_effect = None
    network_guard.return_value = _response(_completion(QUESTION))

    assert generate_quiz_question(CHUNK) == {"topic_id": CHUNK.topic_id, **QUESTION}
    payload = _request_payload(network_guard.call_args.args[0], "test-quiz-model")
    assert _source_payload(payload) == {"excerpt": CHUNK.text, "language": CHUNK.lang}


@pytest.mark.parametrize(
    "change",
    [{"answer_index": 2}, {"answer_index": True}, {"choices": ["A tuple", "A tuple"]}],
    ids=["out-of-range-index", "boolean-index", "duplicate-options"],
)
def test_invalid_provider_question_raises(network_guard: Mock, change: dict[str, object]) -> None:
    network_guard.side_effect = None
    network_guard.return_value = _response(_completion(QUESTION | change))

    with pytest.raises(QuizGenerationError):
        generate_quiz_question(CHUNK)


@pytest.mark.parametrize(
    "payload",
    [
        {"promptFeedback": {"blockReason": "SAFETY"}},
        _completion(QUESTION, finish_reason="MAX_TOKENS"),
        {"candidates": [{"finishReason": "STOP", "content": {"parts": [{"text": "not JSON"}]}}]},
    ],
    ids=["blocked", "truncated", "malformed-json"],
)
def test_unsuccessful_provider_result_raises(network_guard: Mock, payload: dict[str, object]) -> None:
    network_guard.side_effect = None
    network_guard.return_value = _response(payload)

    with pytest.raises(QuizGenerationError):
        generate_quiz_question(CHUNK)


def test_transport_failure_is_reported_as_quiz_generation_error(network_guard: Mock) -> None:
    network_guard.side_effect = URLError("network failure")

    with pytest.raises(QuizGenerationError):
        generate_quiz_question(CHUNK)


def test_http_failure_preserves_status_without_exposing_request_details(network_guard: Mock) -> None:
    network_guard.side_effect = HTTPError("https://example.invalid/", 429, API_KEY, hdrs=None, fp=None)

    with pytest.raises(QuizGenerationError, match="HTTP 429") as error:
        generate_quiz_question(CHUNK)
    assert API_KEY not in str(error.value)


def test_invalid_model_override_never_reaches_provider(
    network_guard: Mock, monkeypatch: pytest.MonkeyPatch
) -> None:
    monkeypatch.setenv("GEMINI_MODEL", "models/not-a-bare-id")

    with pytest.raises(QuizGenerationError, match="bare model ID"):
        generate_quiz_question(CHUNK)
    network_guard.assert_not_called()


@pytest.mark.parametrize(
    "chunk", [replace(CHUNK, text="  "), replace(CHUNK, topic_id=None), replace(CHUNK, topic_id=True)]
)
def test_missing_or_invalid_chunk_data_fails_without_network(network_guard: Mock, chunk: Chunk) -> None:
    with pytest.raises(ValueError):
        generate_quiz_question(chunk)
    network_guard.assert_not_called()


def test_missing_api_key_fails_without_network(network_guard: Mock, monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.delenv("GEMINI_API_KEY", raising=False)

    with pytest.raises(QuizGenerationError, match="GEMINI_API_KEY"):
        generate_quiz_question(CHUNK)
    network_guard.assert_not_called()


def test_keeps_hint_and_explanation_and_drops_a_hint_that_names_the_answer(network_guard: Mock) -> None:
    network_guard.side_effect = None
    answer = QUESTION["choices"][QUESTION["answer_index"]]
    network_guard.return_value = _response(
        _completion(QUESTION | {"hint": "  Think about   order. ", "explanation": "The excerpt says so."})
    )
    question = generate_quiz_question(CHUNK)
    assert question["hint"] == "Think about order."
    assert question["explanation"] == "The excerpt says so."

    network_guard.return_value = _response(_completion(QUESTION | {"hint": f"It is {answer.upper()}."}))
    assert "hint" not in generate_quiz_question(CHUNK)


def test_cuts_a_long_explanation(network_guard: Mock) -> None:
    network_guard.side_effect = None
    network_guard.return_value = _response(_completion(QUESTION | {"explanation": "x " * 900}))
    assert len(generate_quiz_question(CHUNK)["explanation"]) == 1000
