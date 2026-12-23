"""The worker's prompts share one structure and catalog.json with the Edge Function."""

import copy
import json

import pytest

from services.worker import answer_check, flashcard_generator, lecture_summary, quiz_generator
from services.worker.prompts import (
    CATALOG_PATH,
    PromptCatalogError,
    build_prompt,
    catalog,
    check_catalog,
    quiz_examples,
    temperature,
)

HEADINGS = ["## Role", "## Task", "## Rules", "## Examples", "## Context", "## Output format"]


def test_sections_come_in_the_shared_order_and_empty_ones_are_left_out() -> None:
    prompt = build_prompt(
        role="R", task="T", rules=["one", "- two", ""], examples=["E"], context=["C"], output="O"
    )
    positions = [prompt.index(h) for h in HEADINGS]
    assert positions == sorted(positions)
    assert "- one\n- two" in prompt
    short = build_prompt(role="R", task="T", output="O")
    assert "## Rules" not in short and "## Examples" not in short
    with pytest.raises(ValueError):
        build_prompt(role="", task="T", output="O")


def test_every_worker_prompt_uses_the_structure() -> None:
    for instruction in (
        lecture_summary.SYSTEM_INSTRUCTION,
        quiz_generator.SYSTEM_INSTRUCTION,
        flashcard_generator.SYSTEM_INSTRUCTION,
        answer_check.INSTRUCTION,
    ):
        assert instruction.startswith("## Role\n")
        assert "## Task\n" in instruction and "## Output format\n" in instruction


def test_quiz_prompt_has_the_few_shot_examples_and_summary_does_not() -> None:
    for example in catalog()["quiz_examples"]:
        assert example["stem"] in quiz_generator.SYSTEM_INSTRUCTION
        assert example["stem"] not in lecture_summary.SYSTEM_INSTRUCTION
    assert "never copy their wording or topics" in quiz_generator.SYSTEM_INSTRUCTION
    # Quiz feedback (#151): the worker still asks for a hint and an explanation.
    assert "hint" in quiz_generator.SYSTEM_INSTRUCTION and "explanation" in quiz_generator.SYSTEM_INSTRUCTION
    assert quiz_examples()[1].startswith("Example 1 (")


def test_summaries_are_colder_than_quizzes() -> None:
    assert temperature("summary") < temperature("quiz")
    assert temperature("flashcards") <= temperature("summary")
    assert answer_check.answer_check_settings({}).temperature == temperature("answer_check")
    with pytest.raises(KeyError):
        temperature("no-such-task")


def test_each_generator_sends_its_own_temperature(monkeypatch: pytest.MonkeyPatch) -> None:
    sent: dict[str, float | None] = {}

    def fake(name: str, answer: object):  # noqa: ANN202
        def call(**kwargs: object) -> object:
            sent[name] = kwargs.get("temperature")  # type: ignore[assignment]
            return answer

        return call

    monkeypatch.setattr(
        quiz_generator,
        "generate_json",
        fake("quiz", {"stem": "S?", "choices": ["a", "b"], "answer_index": 0}),
    )
    from ml_core.schemas import Chunk

    chunk = Chunk(
        chunk_id="l1_s001",
        lecture_id=1,
        course_id=1,
        text="A deadlock is a cycle of waits.",
        lang="en",
        topic_id=3,
    )
    quiz_generator.generate_quiz_question(chunk)
    monkeypatch.setattr(
        lecture_summary,
        "generate_json",
        fake("summary", {"points": [{"chunk_id": "l1_s001", "text": "A deadlock is a cycle of waits."}]}),
    )
    lecture_summary.generate_lecture_summary([chunk])
    assert sent == {"quiz": temperature("quiz"), "summary": temperature("summary")}


def test_the_catalog_is_the_edge_functions_file_and_a_broken_one_is_refused() -> None:
    assert CATALOG_PATH.parts[-4:] == ("functions", "api", "prompts", "catalog.json")
    good = json.loads(CATALOG_PATH.read_text(encoding="utf-8"))
    check_catalog(good)
    for broken in (
        {**good, "temperatures": {"quiz": 2.5}},
        {**good, "sections": ["role"]},
        {**good, "quiz_examples": good["quiz_examples"][:1]},
    ):
        with pytest.raises(PromptCatalogError):
            check_catalog(broken)
    bad = copy.deepcopy(good)
    bad["quiz_examples"][0]["choices"][1] = bad["quiz_examples"][0]["choices"][0]
    with pytest.raises(PromptCatalogError):
        check_catalog(bad)
