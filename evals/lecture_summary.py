"""Check lecture summaries against the synthetic lecture fixtures.

Pass a JSON file with one summary per case ID, or --generate to call the worker's
generator on every case (needs GEMINI_API_KEY) and score its real output.
"""

import argparse
import json
import os
from collections.abc import Mapping
from pathlib import Path
from typing import TypedDict

from ml_core.schemas import Chunk
from ml_core.text_normalize import normalize_for_eval

CASES_PATH = Path(__file__).with_name("fixtures") / "lecture_summary_cases.json"
MAX_POINTS = 4
MAX_POINT_LENGTH = 240


class SummaryCase(TypedDict):
    chunks: list[dict]
    expected: dict


def _point_problems(point: object, sources: Mapping[str, str]) -> list[str]:
    if not isinstance(point, dict) or point.keys() != {"chunk_id", "text"}:
        return ["each point must have exactly chunk_id and text"]
    chunk_id, text = point["chunk_id"], point["text"]
    if not isinstance(chunk_id, str) or chunk_id not in sources:
        return ["point cites an unknown chunk"]
    if not isinstance(text, str) or not text.strip() or len(text) > MAX_POINT_LENGTH:
        return [f"point text must have 1-{MAX_POINT_LENGTH} characters"]
    if text not in sources[chunk_id]:
        return [f"excerpt is not verbatim in chunk {chunk_id}"]
    return []


def _summary_problems(case: SummaryCase, summary: object) -> list[str]:
    if isinstance(summary, dict) and set(summary) == {"error"}:
        return [f"generation failed: {summary['error']}"]
    if not isinstance(summary, dict) or not isinstance(summary.get("points"), list):
        return ["summary must be an object with a points list"]
    points = summary["points"]
    if not 1 <= len(points) <= MAX_POINTS:
        return [f"summary must have 1-{MAX_POINTS} points"]
    sources = {chunk["chunk_id"]: chunk["text"] for chunk in case["chunks"]}
    problems = [problem for point in points for problem in _point_problems(point, sources)]
    if problems:
        return problems
    texts = [normalize_for_eval(point["text"]) for point in points]
    if len(set(texts)) != len(texts):
        problems.append("points must be distinct")
    cited = {point["chunk_id"] for point in points}
    missing = sorted({point["chunk_id"] for point in case["expected"]["points"]} - cited)
    if missing:
        problems.append(f"summary misses key chunks: {', '.join(missing)}")
    return problems


def evaluate_summary_output(cases: Mapping[str, SummaryCase], output: object) -> dict[str, list[str]]:
    """Return problems by case ID. An empty result means every case passed."""
    if not cases:
        raise ValueError("At least one summary evaluation case is required")
    if not isinstance(output, dict):
        raise ValueError("Summary output must be a JSON object keyed by case ID")
    problems = {case_id: ["Unknown case ID"] for case_id in output.keys() - cases.keys()}
    for case_id, case in cases.items():
        found = _summary_problems(case, output[case_id]) if case_id in output else ["Missing summary"]
        if found:
            problems[case_id] = found
    return problems


def generate_outputs(cases: Mapping[str, SummaryCase]) -> dict[str, object]:
    """Run the worker's real generator on each case; a rejected summary is recorded as an error."""
    from services.worker.lecture_summary import LectureSummaryError, generate_lecture_summary

    outputs: dict[str, object] = {}
    for case_id, case in cases.items():
        try:
            outputs[case_id] = generate_lecture_summary(Chunk(**chunk) for chunk in case["chunks"])
        except LectureSummaryError as exc:
            outputs[case_id] = {"error": str(exc)}
    return outputs


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument("output", nargs="?", type=Path, help="JSON file with one summary per case ID")
    source.add_argument("--generate", action="store_true", help="score live generator output")
    parser.add_argument("--save", type=Path, help="with --generate, write the generated summaries here")
    args = parser.parse_args()
    try:
        cases: dict[str, SummaryCase] = json.loads(CASES_PATH.read_text(encoding="utf-8"))
        if args.generate:
            if not os.environ.get("GEMINI_API_KEY", "").strip():
                raise ValueError("--generate needs GEMINI_API_KEY (use the staging key)")
            output = generate_outputs(cases)
            if args.save:
                text = json.dumps(output, ensure_ascii=False, indent=2) + "\n"
                args.save.write_text(text, encoding="utf-8")
        else:
            output = json.loads(args.output.read_text(encoding="utf-8"))
        failed = evaluate_summary_output(cases, output)
    except (OSError, ValueError) as exc:
        parser.error(str(exc))
    for case_id, problems in sorted(failed.items()):
        print(f"{case_id} failed")
        for problem in problems:
            print(f"  - {problem}")
    if failed:
        return 1
    print(f"All {len(cases)} summary evaluation cases passed")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
