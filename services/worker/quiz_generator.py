"""Generate a draft quiz question from one topic-tagged lecture chunk."""

from typing import TypedDict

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
    ],
    examples=quiz_examples(),
    context="The excerpt, its language and an optional focus come in the user message as JSON.",
    output="JSON with stem, choices and answer_index, the zero-based index of the correct choice.",
)
RESPONSE_SCHEMA: dict[str, object] = {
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
    return QuizQuestion(
        topic_id=topic_id,
        stem=stem.strip(),
        choices=[choice.strip() for choice in choices],
        answer_index=answer_index,
    )
