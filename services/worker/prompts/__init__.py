"""One prompt structure for every worker Gemini call: role, task, rules, examples, context, output format.

The Edge Function twin is supabase/functions/api/prompts/mod.ts. Both read the same catalog.json, which
holds the section order, one temperature per task (cold summaries, warmer quizzes), the grounding rule and
the few-shot quiz examples.
"""

import json
from functools import cache
from pathlib import Path
from typing import Any

CATALOG_PATH = (
    Path(__file__).resolve().parents[3] / "supabase" / "functions" / "api" / "prompts" / "catalog.json"
)
SECTIONS = ("role", "task", "rules", "examples", "context", "format")
TITLES = {
    "role": "Role",
    "task": "Task",
    "rules": "Rules",
    "examples": "Examples",
    "context": "Context",
    "format": "Output format",
}


class PromptCatalogError(ValueError):
    """catalog.json would send a broken prompt or an out-of-range temperature."""


def check_catalog(raw: Any) -> dict[str, Any]:
    """Return the catalog, or raise on one the prompts cannot be built from."""
    if not isinstance(raw, dict) or sorted(raw.get("sections") or []) != sorted(SECTIONS):
        raise PromptCatalogError(f"sections must be exactly {', '.join(SECTIONS)}")
    for task, value in (raw.get("temperatures") or {}).items():
        if isinstance(value, bool) or not isinstance(value, int | float) or not 0 <= value <= 2:
            raise PromptCatalogError(f"temperature for {task} must be 0 to 2")
    if not str(raw.get("grounding_rule") or "").strip():
        raise PromptCatalogError("grounding_rule is empty")
    examples = raw.get("quiz_examples")
    if not isinstance(examples, list) or not 2 <= len(examples) <= 3:
        raise PromptCatalogError("give 2 or 3 quiz examples")
    for number, example in enumerate(examples, start=1):
        choices = example.get("choices") if isinstance(example, dict) else None
        answer = example.get("answer_index") if isinstance(example, dict) else None
        if not (
            str(example.get("stem") or "").strip()
            and isinstance(choices, list)
            and len(set(choices)) == len(choices) == 4
            and type(answer) is int
            and 0 <= answer < 4
        ):
            raise PromptCatalogError(
                f"quiz example {number} needs a stem, 4 distinct choices and answer_index 0-3"
            )
    return raw


@cache
def catalog() -> dict[str, Any]:
    """The shared catalog, read and checked once."""
    return check_catalog(json.loads(CATALOG_PATH.read_text(encoding="utf-8")))


def temperature(task: str) -> float:
    """The temperature for one task, as listed in catalog.json."""
    temperatures = catalog()["temperatures"]
    if task not in temperatures:
        raise KeyError(f"no temperature for task {task!r} in {CATALOG_PATH.name}")
    return float(temperatures[task])


def grounding_rule() -> str:
    return str(catalog()["grounding_rule"])


def _lines(value: str | list[str] | None) -> list[str]:
    if value is None:
        return []
    items = [value] if isinstance(value, str) else value
    return [item for item in items if isinstance(item, str) and item.strip()]


def build_prompt(
    *,
    role: str,
    task: str | list[str],
    output: str | list[str],
    rules: list[str] | None = None,
    examples: list[str] | None = None,
    context: str | list[str] | None = None,
) -> str:
    """Render a prompt in the shared section order; a section with nothing in it is left out."""
    body = {
        "role": _lines(role),
        "task": _lines(task),
        "rules": [rule if rule.startswith("- ") else f"- {rule}" for rule in _lines(rules)],
        "examples": _lines(examples),
        "context": _lines(context),
        "format": _lines(output),
    }
    if not (body["role"] and body["task"] and body["format"]):
        raise ValueError("a prompt needs a role, a task and an output format")
    order = catalog()["sections"]
    return "\n\n".join(f"## {TITLES[s]}\n" + "\n".join(body[s]) for s in order if body[s])


def quiz_examples(examples: list[dict[str, Any]] | None = None) -> list[str]:
    """The few-shot block for quiz prompts: 2-3 worked example questions, marked as style only."""
    chosen = catalog()["quiz_examples"] if examples is None else examples
    blocks = [
        "These example questions show the style wanted. They are not from this lecture: "
        "never copy their wording or topics."
    ]
    for number, example in enumerate(chosen, start=1):
        lines = [f"Example {number} ({example['lang']}):", f"stem: {example['stem']}"]
        lines += [f"  {i}) {choice}" for i, choice in enumerate(example["choices"])]
        lines += [f"answer_index: {example['answer_index']}", f"why it is a good question: {example['why']}"]
        blocks.append("\n".join(lines))
    return blocks
