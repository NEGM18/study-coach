"""Acceptance coverage for the lecture-summary fixture evaluation."""

import copy
import json
from pathlib import Path

import pytest

from evals.lecture_summary import SummaryCase, evaluate_summary_output

FIXTURES = Path(__file__).resolve().parents[2] / "evals" / "fixtures"
CASES: dict[str, SummaryCase] = json.loads(
    (FIXTURES / "lecture_summary_cases.json").read_text(encoding="utf-8")
)
EXAMPLE = json.loads((FIXTURES / "lecture_summary_example_outputs.json").read_text(encoding="utf-8"))


def test_example_outputs_pass() -> None:
    assert evaluate_summary_output(CASES, EXAMPLE) == {}


def _broken(case_id: str, index: int, **changes: str) -> dict:
    output = copy.deepcopy(EXAMPLE)
    output[case_id]["points"][index].update(changes)
    return output


@pytest.mark.parametrize(
    ("output", "problem"),
    [
        (_broken("en_binary_search", 1, text="Binary search needs sorted input."), "not verbatim"),
        (_broken("ar_primary_key", 0, chunk_id="nope"), "unknown chunk"),
        (_broken("ar_primary_key", 0, chunk_id="key-rules", text="ولا يجوز أن تكون فارغة."), "misses key"),
        (_broken("en_binary_search", 0, text=" "), "1-240 characters"),
    ],
)
def test_ungrounded_or_incomplete_summaries_fail(output: dict, problem: str) -> None:
    failed = evaluate_summary_output(CASES, output)
    assert any(problem in message for messages in failed.values() for message in messages)


def test_missing_unknown_and_oversized_cases_fail() -> None:
    output = {"ar_primary_key": {"points": EXAMPLE["ar_primary_key"]["points"] * 3}, "extra": {}}
    failed = evaluate_summary_output(CASES, output)
    assert failed["en_binary_search"] == ["Missing summary"]
    assert failed["extra"] == ["Unknown case ID"]
    assert failed["ar_primary_key"] == ["summary must have 1-4 points"]


def test_duplicate_points_fail() -> None:
    point = EXAMPLE["ar_primary_key"]["points"][0]
    failed = evaluate_summary_output(CASES, {**EXAMPLE, "ar_primary_key": {"points": [point, point]}})
    assert "points must be distinct" in failed["ar_primary_key"]


def test_requires_cases_and_an_object() -> None:
    with pytest.raises(ValueError):
        evaluate_summary_output({}, {})
    with pytest.raises(ValueError):
        evaluate_summary_output(CASES, [])


def test_generation_errors_are_reported() -> None:
    failed = evaluate_summary_output(CASES, {**EXAMPLE, "ar_primary_key": {"error": "excerpt not found"}})
    assert failed == {"ar_primary_key": ["generation failed: excerpt not found"]}
