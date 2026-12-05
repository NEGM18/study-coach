"""Issue #27 & #53: Run extraction + cleaning pipeline on raw lecture decks across active courses.

Reads raw folder mappings and lecture-ID regexes strictly from YAML config, asserts
distinct lecture_id counts per course, logs CleaningLog counts, and writes a 30-chunk
anonymized spot-check report.
"""

import argparse
import json
import random
import re
from pathlib import Path
from typing import Any

import yaml

from ml_core.cleaning_log import CleaningLog
from ml_core.schemas import Chunk
from ml_core.topics.clean import anonymize_text, clean_chunks
from ml_core.topics.extract import extract_file


def load_course_specs(config: dict[str, Any]) -> list[dict[str, Any]]:
    """Return configured raw course directory mappings from YAML."""
    specs = config.get("raw_courses")
    if not specs or not isinstance(specs, list):
        raise ValueError("Missing 'raw_courses' list in topics configuration YAML.")
    return specs


def parse_lecture_id(file_path: Path, course_id: int, pattern: str) -> int:
    """Derive deterministic unique integer lecture_id from filename via configured regex."""
    match = re.search(pattern, file_path.stem, re.IGNORECASE)
    if match is None:
        raise ValueError(
            f"Filename '{file_path.name}' failed to match lecture regex '{pattern}' for course {course_id}."
        )
    lec_num = int(match.group(1))
    return course_id * 100 + lec_num


def extract_raw_chunks(raw_dir: Path, config: dict[str, Any]) -> tuple[list[Chunk], dict[str, str]]:
    """Extract all slides across configured courses into Chunk objects."""
    all_chunks: list[Chunk] = []
    original_texts: dict[str, str] = {}

    for spec in load_course_specs(config):
        course_code = str(spec["course_code"])
        course_id = int(spec["course_id"])
        folder = str(spec["folder"])
        regex = str(spec["lecture_regex"])
        expected_decks = int(spec.get("expected_decks", 0))

        course_path = raw_dir / folder
        if not course_path.exists():
            raise FileNotFoundError(f"Configured raw course folder not found: {course_path}")

        deck_files = sorted(
            [f for f in course_path.iterdir() if f.suffix.lower() in {".pdf", ".pptx"}],
            key=lambda f: f.name,
        )
        seen_lectures: set[int] = set()
        for deck_file in deck_files:
            lecture_id = parse_lecture_id(deck_file, course_id, regex)
            if lecture_id in seen_lectures:
                raise AssertionError(
                    f"Duplicate lecture_id {lecture_id} parsed in '{folder}' on file '{deck_file.name}'."
                )
            seen_lectures.add(lecture_id)

            pages = extract_file(deck_file, settings=config)
            for page in pages:
                chunk_id = f"c_{course_code}_l{lecture_id}_s{page.slide_no:02d}"
                chunk = Chunk(
                    chunk_id=chunk_id,
                    course_id=course_id,
                    lecture_id=lecture_id,
                    text=page.text,
                    slide_no=page.slide_no,
                )
                all_chunks.append(chunk)
                original_texts[chunk_id] = page.text

        if expected_decks > 0:
            actual_decks = len(seen_lectures)
            assert actual_decks == expected_decks, (
                f"Expected {expected_decks} distinct lecture_ids for '{course_code}', got {actual_decks}"
            )

    return all_chunks, original_texts


def generate_spot_check_report(
    sampled_chunks: list[Chunk],
    original_texts: dict[str, str],
    log: CleaningLog,
    output_path: Path,
    name_map: dict[str, str] | None = None,
) -> None:
    """Generate Markdown report comparing original (anonymized) vs cleaned text side-by-side."""
    output_path.parent.mkdir(parents=True, exist_ok=True)
    lines: list[str] = [
        "# Topics Cleaning Pipeline 30-Chunk Spot-Check",
        "",
        "Verifies 8-step cleaning + anonymization across active courses.",
        "",
        "## Cleaning Audit Trail Summary",
        "",
        "| Step | Rows Before | Rows After | Delta | Reason |",
        "| --- | --- | --- | --- | --- |",
    ]
    for row in log.rows:
        delta = int(row["rows_before"]) - int(row["rows_after"])
        lines.append(
            f"| `{row['step']}` | {row['rows_before']} | {row['rows_after']} | -{delta} | {row['reason']} |"
        )

    lines.extend(["", f"## Spot-Check Sample ({len(sampled_chunks)} Chunks, Seed 42)", ""])
    for idx, c in enumerate(sampled_chunks, start=1):
        raw_orig = anonymize_text(original_texts.get(c.chunk_id, "").strip(), name_map or {})
        orig = " ".join(raw_orig.split())
        cleaned = " ".join(c.text.strip().split())
        lines.append(
            f"### Chunk {idx}: `{c.chunk_id}` (Course {c.course_id}, Lec: `{c.lecture_id}`, Lang: `{c.lang}`)"
        )
        lines.append("")
        lines.append("- **Original Slide Text (Anonymized)**:")
        lines.append("")
        lines.append("```text")
        lines.append(orig)
        lines.append("```")
        lines.append("")
        lines.append("- **Cleaned & Normalized Chunk**:")
        lines.append("")
        lines.append("```text")
        lines.append(cleaned)
        lines.append("```")
        lines.append("")

    output_path.write_text("\n".join(lines), encoding="utf-8")


def main() -> None:
    parser = argparse.ArgumentParser(description="Run topics extraction and cleaning pipeline.")
    parser.add_argument(
        "--config",
        type=str,
        default="ml/topics/configs/topics_config.yaml",
        help="Path to topics YAML configuration file.",
    )
    args = parser.parse_args()

    with Path(args.config).open("r", encoding="utf-8") as f:
        config = yaml.safe_load(f)

    raw_dir = Path(config.get("raw_data_dir", "ml/data/raw/topics"))
    print(f"Extracting lecture decks from {raw_dir}...")
    raw_chunks, original_texts = extract_raw_chunks(raw_dir, config)
    print(f"Extracted {len(raw_chunks)} raw slides across {len({c.course_id for c in raw_chunks})} courses.")

    cleaning_log = CleaningLog("topics")
    config["cleaning_log"] = cleaning_log
    cleaned_chunks = clean_chunks(raw_chunks, config)
    print(f"Cleaning complete: {len(raw_chunks)} -> {len(cleaned_chunks)} chunks.")

    log_path = Path(config.get("cleaning_log_path", "ml/topics/cleaning_log.csv"))
    cleaning_log.save(str(log_path))

    mapping_path = Path(config.get("professor_mapping_path", "ml/topics/.professor_mapping.json"))
    name_map = json.loads(mapping_path.read_text(encoding="utf-8")) if mapping_path.exists() else {}

    rng = random.Random(int(config.get("seed", 42)))
    sampled = rng.sample(
        cleaned_chunks, min(int(config.get("num_spot_check_chunks", 30)), len(cleaned_chunks))
    )
    report_path = Path(config.get("spot_check_output", "ml/topics/spot_check_30.md"))
    generate_spot_check_report(sampled, original_texts, cleaning_log, report_path, name_map=name_map)
    print(f"Saved audit log to {log_path} and spot-check report to {report_path}.")


if __name__ == "__main__":
    main()
