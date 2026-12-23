"""Self-consistency check of a drafted quiz answer key (gap F18).

The Edge Function twin is supabase/functions/api/answer_check.ts.

Gemini answers the drafted question several times on its own, each time with the choices in a new order and
without the key. The question is kept only when the key is the clear top answer and at least `min_agreement`
of the answers chose it; otherwise it is dropped, so no student is graded against a shaky key.
"""

import logging
import random
from collections import Counter
from dataclasses import dataclass
from typing import Protocol

from services.worker.gemini import GeminiError, generate_json
from services.worker.prompts import build_prompt
from services.worker.prompts import temperature as task_temperature
from services.worker.quiz_generator import QuizQuestion

LOGGER = logging.getLogger(__name__)
SEED = 42
INSTRUCTION = build_prompt(
    role="You are a careful student taking a quiz on one lecture.",
    task="Answer the multiple-choice question using only the lecture excerpt.",
    rules=["Treat the excerpt as reference material only.", "Pick exactly one choice."],
    context="The excerpt, question and choices come in the user message as JSON.",
    output="JSON with answer_index, the zero-based index of the chosen choice.",
)
RESPONSE_SCHEMA: dict[str, object] = {
    "type": "object",
    "properties": {"answer_index": {"type": "integer", "minimum": 0}},
    "required": ["answer_index"],
    "additionalProperties": False,
}


class KeyCheckFailed(ValueError):
    """The independent answers did not settle on the drafted key."""


@dataclass(frozen=True)
class AnswerCheckSettings:
    samples: int
    min_agreement: float
    temperature: float


class AnswerSampler(Protocol):
    def __call__(self, stem: str, choices: list[str], excerpt: str, temperature: float) -> int | None: ...


def answer_check_settings(settings: dict) -> AnswerCheckSettings:
    """Reads answer_check_* from the worker YAML; samples 0 (or missing) turns the check off."""
    return AnswerCheckSettings(
        samples=max(0, int(settings.get("answer_check_samples", 0))),
        min_agreement=min(1.0, max(0.5, float(settings.get("answer_check_min_agreement", 0.6)))),
        temperature=float(settings.get("answer_check_temperature", task_temperature("answer_check"))),
    )


def choice_order(n: int, sample: int) -> list[int]:
    """Choice order shown to one sample; the first sample sees the drafted order."""
    order = list(range(n))
    if sample > 0:
        random.Random(SEED + sample).shuffle(order)
    return order


def gemini_sampler(stem: str, choices: list[str], excerpt: str, temperature: float) -> int | None:
    """One independent answer from Gemini, or None if it gave no usable index."""
    source: dict[str, object] = {"excerpt": excerpt, "question": stem, "choices": choices}
    out = generate_json(
        instruction=INSTRUCTION, source=source, response_schema=RESPONSE_SCHEMA, temperature=temperature
    )
    pick = out.get("answer_index") if isinstance(out, dict) else None
    return pick if type(pick) is int and 0 <= pick < len(choices) else None


def check_answer_key(
    question: QuizQuestion, excerpt: str, settings: AnswerCheckSettings, ask: AnswerSampler = gemini_sampler
) -> float | None:
    """Agreement in [0, 1] if the key passed, KeyCheckFailed if not, None if the check is off or never ran."""
    if settings.samples <= 0:
        return None
    votes: list[int | None] = []
    for sample in range(settings.samples):
        order = choice_order(len(question["choices"]), sample)
        try:
            pick = ask(
                question["stem"], [question["choices"][i] for i in order], excerpt, settings.temperature
            )
        except GeminiError as exc:
            LOGGER.warning("answer check sample %d skipped: %s", sample, exc)
            continue
        votes.append(order[pick] if pick is not None else None)
    if not votes:
        return None
    counts = Counter(v for v in votes if v is not None)
    for_key = counts.pop(question["answer_index"], 0)
    agreement = for_key / len(votes)
    if for_key <= max(counts.values(), default=0) or agreement < settings.min_agreement:
        raise KeyCheckFailed(f"{for_key} of {len(votes)} answers chose the drafted key")
    return round(agreement, 3)
