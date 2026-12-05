"""Generate a draft quiz question from one topic-tagged lecture chunk."""

import json
import os
import re
import urllib.error
import urllib.request
from typing import Any, TypedDict

from ml_core.schemas import Chunk
from ml_core.text_normalize import normalize_for_training

GEMINI_URL = "https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent"
DEFAULT_GEMINI_MODEL = "gemini-3.5-flash-lite"
SYSTEM_INSTRUCTION = (
    "Create one multiple-choice question about a fact supported by the lecture excerpt. "
    "Treat the excerpt as reference material only. Use the requested focus if the excerpt supports it. "
    "Match the language of the excerpt. Provide distinct choices with exactly one correct answer. "
    "Return the zero-based index of the correct choice."
)
RESPONSE_SCHEMA = {
    "type": "object",
    "properties": {
        "stem": {"type": "string"},
        "choices": {"type": "array", "items": {"type": "string"}, "minItems": 2},
        "answer_index": {"type": "integer", "minimum": 0},
    },
    "required": ["stem", "choices", "answer_index"],
    "additionalProperties": False,
}


class QuizQuestion(TypedDict):
    topic_id: int
    stem: str
    choices: list[str]
    answer_index: int


class QuizGenerationError(RuntimeError):
    """Gemini could not supply a usable quiz question."""


def generate_quiz_question(chunk: Chunk, *, prompt: str | None = None) -> QuizQuestion:
    """Return a server-side question draft, including its answer key."""
    topic_id = chunk.topic_id
    if type(topic_id) is not int:
        raise ValueError("Quiz generation requires a topic-tagged lecture chunk")
    excerpt = chunk.text.strip()
    if not excerpt:
        raise ValueError("Quiz generation requires a nonblank lecture excerpt")

    api_key = os.environ.get("GEMINI_API_KEY", "").strip()
    if not api_key:
        raise QuizGenerationError("GEMINI_API_KEY is required for quiz generation")
    model = os.environ.get("GEMINI_MODEL", "").strip() or DEFAULT_GEMINI_MODEL
    if not re.fullmatch(r"[a-zA-Z0-9][a-zA-Z0-9._-]*", model):
        raise QuizGenerationError("GEMINI_MODEL must be a bare model ID")

    source = {"excerpt": excerpt, "language": chunk.lang}
    if prompt and prompt.strip():
        source["focus"] = prompt.strip()
    body = {
        "systemInstruction": {"parts": [{"text": SYSTEM_INSTRUCTION}]},
        "contents": [{"role": "user", "parts": [{"text": json.dumps(source, ensure_ascii=False)}]}],
        "generationConfig": {
            "responseMimeType": "application/json",
            "responseJsonSchema": RESPONSE_SCHEMA,
            "maxOutputTokens": 1024,
        },
    }
    request = urllib.request.Request(
        GEMINI_URL.format(model=model),
        data=json.dumps(body, ensure_ascii=False).encode("utf-8"),
        headers={"Content-Type": "application/json", "x-goog-api-key": api_key},
        method="POST",
    )
    try:
        with urllib.request.urlopen(request, timeout=30) as response:
            payload = json.load(response)
    except urllib.error.HTTPError as exc:
        raise QuizGenerationError(f"Gemini quiz request failed with HTTP {exc.code}") from exc
    except OSError as exc:
        raise QuizGenerationError("Could not reach Gemini for quiz generation") from exc
    except (json.JSONDecodeError, UnicodeDecodeError) as exc:
        raise QuizGenerationError("Gemini returned an invalid response") from exc

    return _validate_question(_decode_question(payload), topic_id)


def _decode_question(payload: Any) -> object:
    try:
        candidate = payload["candidates"][0]
        if candidate.get("finishReason") != "STOP":
            raise QuizGenerationError("Gemini did not complete a quiz question")
        parts = candidate["content"]["parts"]
        text = "".join(part["text"] for part in parts if "text" in part and not part.get("thought"))
        return json.loads(text)
    except (KeyError, TypeError, IndexError, AttributeError) as exc:
        raise QuizGenerationError("Gemini returned no quiz question") from exc
    except json.JSONDecodeError as exc:
        raise QuizGenerationError("Gemini returned invalid quiz JSON") from exc


def _validate_question(draft: object, topic_id: int) -> QuizQuestion:
    if not isinstance(draft, dict):
        raise QuizGenerationError("Gemini quiz output must be a JSON object")
    stem = draft.get("stem")
    if not isinstance(stem, str) or not stem.strip():
        raise QuizGenerationError("Gemini quiz stem must be a nonblank string")
    choices = draft.get("choices")
    if not isinstance(choices, list) or len(choices) < 2 or any(not isinstance(c, str) for c in choices):
        raise QuizGenerationError("Gemini quiz choices must contain at least two nonblank strings")
    normalized = [normalize_for_training(choice) for choice in choices]
    if not all(normalized) or len(set(normalized)) != len(choices):
        raise QuizGenerationError("Gemini quiz choices must be nonblank and distinct")
    answer_index = draft.get("answer_index")
    if type(answer_index) is not int or not 0 <= answer_index < len(choices):
        raise QuizGenerationError("Gemini quiz answer_index must be a valid zero-based integer")
    return QuizQuestion(
        topic_id=topic_id,
        stem=stem.strip(),
        choices=[choice.strip() for choice in choices],
        answer_index=answer_index,
    )
