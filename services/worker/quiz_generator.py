"""Generate a draft quiz question from one topic-tagged lecture chunk."""

from typing import NotRequired, TypedDict

from ml_core.schemas import Chunk
from ml_core.text_normalize import normalize_for_training
from services.worker.gemini import GeminiError, generate_json
from services.worker.prompts import build_prompt, grounding_rule, quiz_examples, temperature

SYSTEM_INSTRUCTION = build_prompt(
    role="You write multiple-choice quiz questions for an Egyptian university student from their lecture.",
    task="Create one multiple-choice question about an idea supported by the lecture excerpt.",
    rules=[
        grounding_rule(),
        "Treat the excerpt as reference material only. Use the requested focus if the excerpt supports it.",
        "Test understanding or application, not a copied sentence; wrong choices are plausible terms.",
        "Match the language of the excerpt, keeping English technical terms as the lecturer says them.",
        "Provide distinct choices with exactly one correct answer.",
        "Also give a hint: one short sentence that points to the idea without naming the answer.",
        "And an explanation: 1 to 3 sentences on why the correct choice is right, using only the excerpt, "
        "in the excerpt's language.",
    ],
    examples=quiz_examples(),
    context="The excerpt, its language and an optional focus come in the user message as JSON.",
    output="JSON with stem, choices, answer_index (zero-based), hint and explanation.",
)
HINT_CHARS = 300
EXPLANATION_CHARS = 1000
RESPONSE_SCHEMA: dict[str, object] = {
    "type": "object",
    "properties": {
        "stem": {"type": "string"},
        "choices": {"type": "array", "items": {"type": "string"}, "minItems": 2},
        "answer_index": {"type": "integer", "minimum": 0},
        "hint": {"type": "string"},
        "explanation": {"type": "string"},
    },
    "required": ["stem", "choices", "answer_index"],
    "additionalProperties": False,
}


class QuizQuestion(TypedDict):
    topic_id: int
    stem: str
    choices: list[str]
    answer_index: int
    hint: NotRequired[str]
    explanation: NotRequired[str]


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

    source: dict[str, object] = {"excerpt": excerpt, "language": chunk.lang}
    if prompt and prompt.strip():
        source["focus"] = prompt.strip()
    try:
        draft = generate_json(
            instruction=SYSTEM_INSTRUCTION,
            source=source,
            response_schema=RESPONSE_SCHEMA,
            temperature=temperature("quiz"),
        )
    except GeminiError as exc:
        raise QuizGenerationError(f"Quiz generation failed: {exc}") from exc

    return _validate_question(draft, topic_id)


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
    choices = [choice.strip() for choice in choices]
    question = QuizQuestion(topic_id=topic_id, stem=stem.strip(), choices=choices, answer_index=answer_index)
    hint = _hint(draft.get("hint"), choices[answer_index])
    explanation = _clean_text(draft.get("explanation"), EXPLANATION_CHARS)
    if hint:
        question["hint"] = hint
    if explanation:
        question["explanation"] = explanation
    return question


def _clean_text(value: object, max_chars: int) -> str | None:
    """Collapsed whitespace, cut to max_chars; None when missing or blank."""
    if not isinstance(value, str):
        return None
    text = " ".join(value.split())
    if not text:
        return None
    return text if len(text) <= max_chars else text[: max_chars - 1] + "…"


def _hint(value: object, answer: str) -> str | None:
    """The hint, or None when it names the right choice and would give the answer away."""
    hint = _clean_text(value, HINT_CHARS)
    normal_answer = " ".join(answer.split()).lower()
    if hint and len(normal_answer) >= 3 and normal_answer in hint.lower():
        return None
    return hint
