"""Check quiz generator output against curated lecture excerpts and answers.

Pass a JSON file with one question per case ID, or --generate to call the worker's
generator on every case (needs GEMINI_API_KEY) and score its real output.
"""

import argparse
import json
import os
from collections.abc import Mapping
from pathlib import Path
from typing import TypedDict

from ml_core.schemas import Chunk
from ml_core.speech.chunking import text_lang
from ml_core.text_normalize import normalize_for_eval, normalize_for_training

CASES_PATH = Path(__file__).with_name("fixtures") / "quiz_cases.json"


class QuizCase(TypedDict):
    topic_id: int
    excerpt: str
    prompt: str
    accepted_answers: list[str]


def _question_problems(case: QuizCase, question: object) -> list[str]:
    if isinstance(question, dict) and set(question) == {"error"}:
        return [f"generation failed: {question['error']}"]
    if not isinstance(question, dict):
        return ["Question must be a JSON object"]

    problems = []
    topic_id = question.get("topic_id")
    if type(topic_id) is not int or topic_id != case["topic_id"]:
        problems.append("topic_id must match the expected topic")
    stem = question.get("stem")
    if not isinstance(stem, str) or not stem.strip():
        problems.append("stem must be a nonblank string")

    choices = question.get("choices")
    if not isinstance(choices, list) or len(choices) < 2 or any(not isinstance(c, str) for c in choices):
        return [*problems, "choices must contain at least two nonblank strings"]
    normalized = [normalize_for_training(choice) for choice in choices]
    if not all(normalized):
        problems.append("choices must contain at least two nonblank strings")
    if len(set(normalized)) != len(normalized):
        problems.append("choices must be distinct")

    accepted = {normalize_for_eval(answer) for answer in case["accepted_answers"]}
    scored_choices = [normalize_for_eval(choice) for choice in choices]
    answer_index = question.get("answer_index")
    if type(answer_index) is not int or not 0 <= answer_index < len(choices):
        problems.append("answer_index must be a valid zero-based integer")
    elif scored_choices[answer_index] not in accepted:
        problems.append("Indexed answer does not match the expected answer")
    elif sum(choice in accepted for choice in scored_choices) != 1:
        problems.append("choices must contain exactly one accepted answer")
    return problems


def evaluate_quiz_output(cases: Mapping[str, QuizCase], output: object) -> dict[str, list[str]]:
    """Return problems by case ID. An empty result means every case passed."""
    if not cases:
        raise ValueError("At least one quiz evaluation case is required")
    if not isinstance(output, dict) or any(not isinstance(key, str) for key in output):
        raise ValueError("Quiz output must be a JSON object keyed by case ID")

    problems = {case_id: ["Unknown case ID"] for case_id in output.keys() - cases.keys()}
    for case_id, case in cases.items():
        found = _question_problems(case, output[case_id]) if case_id in output else ["Missing question"]
        if found:
            problems[case_id] = found
    return problems


def _unique_keys(pairs: list[tuple[str, object]]) -> dict[str, object]:
    result: dict[str, object] = {}
    for key, value in pairs:
        if key in result:
            raise ValueError(f"Duplicate JSON key {key!r}")
        result[key] = value
    return result


def generate_outputs(cases: Mapping[str, QuizCase]) -> dict[str, object]:
    """Run the worker's real generator on each case's excerpt, prompt and topic only."""
    from services.worker.quiz_generator import QuizGenerationError, generate_quiz_question

    outputs: dict[str, object] = {}
    for case_id, case in cases.items():
        excerpt = case["excerpt"]
        chunk = Chunk(case_id, 0, 0, excerpt, lang=text_lang(excerpt), topic_id=case["topic_id"])
        try:
            outputs[case_id] = generate_quiz_question(chunk, prompt=case["prompt"])
        except (QuizGenerationError, ValueError) as exc:
            outputs[case_id] = {"error": str(exc)}
    return outputs


def _load_output(args: argparse.Namespace, cases: Mapping[str, QuizCase]) -> object:
    if not args.generate:
        return json.loads(args.output.read_text(encoding="utf-8"), object_pairs_hook=_unique_keys)
    if not os.environ.get("GEMINI_API_KEY", "").strip():
        raise ValueError("--generate needs GEMINI_API_KEY (use the staging key)")
    output = generate_outputs(cases)
    if args.save:
        args.save.write_text(json.dumps(output, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    return output


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument("output", nargs="?", type=Path, help="JSON file with one question per case ID")
    source.add_argument("--generate", action="store_true", help="score live generator output")
    parser.add_argument("--save", type=Path, help="with --generate, write the generated questions here")
    args = parser.parse_args()
    try:
        cases: dict[str, QuizCase] = json.loads(CASES_PATH.read_text(encoding="utf-8"))
        output = _load_output(args, cases)
        failed = evaluate_quiz_output(cases, output)
    except (OSError, ValueError) as exc:
        parser.error(str(exc))

    if failed:
        for case_id, problems in sorted(failed.items()):
            print(f"{case_id} failed")
            for problem in problems:
                print(f"  - {problem}")
        return 1

    print(f"All {len(cases)} quiz evaluation cases passed")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
