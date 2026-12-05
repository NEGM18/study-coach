"""Tests for the segment-type evaluator with made-up review rows."""

import csv
from pathlib import Path

import pytest

from ml.speech.scripts.evaluate_segment_types import build_report, read_review, score

ROWS = [
    ["unit_id", "start", "llm_label", "label", "text"],
    ["u_0", "0:01", "ADMIN", "ADMIN", "الميدترم الاسبوع الجاي"],
    ["u_1", "0:05", "CONTENT", "CONTENT", "ال cache بيخزن اخر blocks"],
    ["u_2", "0:09", "CONTENT", "STUDENT", "يعني ايه miss"],
    ["u_3", "0:12", "CONTENT", "CONTENT", "لما يحصل miss بنروح لل memory"],
]


def _write_garbled(path: Path) -> None:
    """Write the rows the way the spreadsheet export did: UTF-8 bytes re-read as Latin-1."""
    with path.open("w", encoding="utf-8", newline="") as handle:
        writer = csv.writer(handle)
        for row in ROWS:
            writer.writerow([cell.encode("utf-8").decode("latin-1") for cell in row])


def test_read_review_repairs_text(tmp_path: Path) -> None:
    path = tmp_path / "review.csv"
    _write_garbled(path)

    records = read_review(path)

    assert [r["text"] for r in records] == [row[4] for row in ROWS[1:]]
    assert [r["label"] for r in records] == ["ADMIN", "CONTENT", "STUDENT", "CONTENT"]


def test_score_counts_what_the_app_keeps_and_drops() -> None:
    gold = ["ADMIN", "CONTENT", "STUDENT", "CONTENT"]
    pred = ["ADMIN", "CONTENT", "CONTENT", "STUDENT"]

    m = score(gold, pred)

    assert m["accuracy"] == pytest.approx(0.5)
    assert m["content_precision"] == pytest.approx(0.5)
    assert m["content_recall"] == pytest.approx(0.5)
    assert (m["noncontent_kept"], m["noncontent_total"]) == (1, 2)
    assert (m["content_dropped"], m["content_total"]) == (1, 2)


def test_build_report_scores_file_columns_and_the_fallback(tmp_path: Path) -> None:
    path = tmp_path / "review.csv"
    _write_garbled(path)
    config = {"reviews": [{"lecture": "lec_a", "path": str(path)}], "label_columns": ["llm_label"]}

    report = build_report(config)

    assert "### lec_a" in report
    assert "| llm_label | 0.750 |" in report
    assert "| offline_fallback | 0.500 |" in report
    assert "يعني" not in report  # aggregate numbers only, never transcript text
