"""Offline coverage for source-grounded lecture summaries."""

import io
import json
from dataclasses import replace
from pathlib import Path
from unittest.mock import Mock
from urllib.error import URLError

import pytest

from ml_core.schemas import Chunk
from services.worker.lecture_summary import LectureSummaryError, generate_lecture_summary

CHUNK = Chunk("chunk-1", 10, 1, "A tuple is immutable.", lang="en")
POINT = {"chunk_id": CHUNK.chunk_id, "text": CHUNK.text}
CASES = Path(__file__).resolve().parents[2] / "evals" / "fixtures" / "lecture_summary_cases.json"


@pytest.fixture(autouse=True)
def network_guard(monkeypatch: pytest.MonkeyPatch) -> Mock:
    monkeypatch.setenv("GEMINI_API_KEY", "test-summary-key")
    monkeypatch.delenv("GEMINI_MODEL", raising=False)
    network = Mock(side_effect=AssertionError("Live Gemini calls are not allowed in these tests"))
    monkeypatch.setattr("services.worker.gemini.urllib.request.urlopen", network)
    return network


def _mock_summary(network: Mock, summary: object) -> None:
    parts = [{"text": json.dumps(summary, ensure_ascii=False)}]
    payload = {"candidates": [{"finishReason": "STOP", "content": {"parts": parts}}]}
    network.side_effect = None
    network.return_value = io.BytesIO(json.dumps(payload, ensure_ascii=False).encode("utf-8"))


@pytest.mark.parametrize("case_id", ["en_binary_search", "ar_primary_key"])
def test_summary_preserves_exact_excerpts_citations_and_order(network_guard: Mock, case_id: str) -> None:
    case = json.loads(CASES.read_text(encoding="utf-8"))[case_id]
    chunks = [Chunk(**chunk) for chunk in case["chunks"]]
    _mock_summary(network_guard, case["expected"])
    blank = replace(chunks[0], chunk_id="blank", text=" \t ")

    summary = generate_lecture_summary(iter([chunks[0], blank, *chunks[1:]]))

    assert summary == case["expected"]
    texts_by_id = {chunk.chunk_id: chunk.text for chunk in chunks}
    assert all(point["text"] in texts_by_id[point["chunk_id"]] for point in summary["points"])
    network_guard.assert_called_once()
    request = network_guard.call_args.args[0]
    body = json.loads(request.data)
    assert json.loads(body["contents"][0]["parts"][0]["text"]) == {
        "chunks": [{"chunk_id": chunk.chunk_id, "text": chunk.text, "lang": chunk.lang} for chunk in chunks]
    }
    assert body["generationConfig"]["responseMimeType"] == "application/json"


@pytest.mark.parametrize(
    "chunks",
    [
        [],
        [replace(CHUNK, text="  ")],
        [replace(CHUNK, chunk_id="  ")],
        [CHUNK, replace(CHUNK, text=" ")],
        [CHUNK, replace(CHUNK, chunk_id="chunk-2", course_id=20)],
        [CHUNK, replace(CHUNK, chunk_id="chunk-2", lecture_id=2)],
    ],
    ids=["empty", "blank-text", "blank-id", "duplicate-id", "mixed-courses", "mixed-lectures"],
)
def test_invalid_chunks_fail_without_network(network_guard: Mock, chunks: list[Chunk]) -> None:
    with pytest.raises(LectureSummaryError):
        generate_lecture_summary(chunks)

    network_guard.assert_not_called()


@pytest.mark.parametrize(
    "draft",
    [
        [],
        {"points": []},
        {"points": "A tuple is immutable."},
        {"points": [{"chunk_id": CHUNK.chunk_id}]},
        {"points": [POINT | {"chunk_id": "unknown"}]},
        {"points": [POINT | {"text": "A tuple can be edited."}]},
        {"points": [POINT | {"text": "A list is mutable."}]},
        {"points": [POINT | {"text": ""}]},
        {"points": [POINT, POINT]},
    ],
    ids=[
        "nonobject",
        "no-points",
        "wrong-points-type",
        "missing-point-text",
        "unknown-citation",
        "invented-text",
        "wrong-citation",
        "blank-excerpt",
        "duplicated-point",
    ],
)
def test_invalid_provider_points_are_rejected(network_guard: Mock, draft: object) -> None:
    other = replace(CHUNK, chunk_id="chunk-2", text="A list is mutable.")
    _mock_summary(network_guard, draft)

    with pytest.raises(LectureSummaryError):
        generate_lecture_summary([CHUNK, other])


def test_enforces_point_count_limit(network_guard: Mock) -> None:
    chunks = [
        replace(CHUNK, chunk_id=f"chunk-{index}", text=f"Example number {index}.") for index in range(5)
    ]
    points = [{"chunk_id": chunk.chunk_id, "text": chunk.text} for chunk in chunks]
    max_summary = {"points": points[:4]}
    _mock_summary(network_guard, max_summary)
    assert generate_lecture_summary(chunks) == max_summary

    _mock_summary(network_guard, {"points": points})
    with pytest.raises(LectureSummaryError):
        generate_lecture_summary(chunks)


def test_enforces_excerpt_length_limit(network_guard: Mock) -> None:
    chunk = replace(CHUNK, text="a" * 241)
    max_summary = {"points": [{"chunk_id": chunk.chunk_id, "text": chunk.text[:240]}]}
    _mock_summary(network_guard, max_summary)
    assert generate_lecture_summary([chunk]) == max_summary

    _mock_summary(network_guard, {"points": [{"chunk_id": chunk.chunk_id, "text": chunk.text}]})
    with pytest.raises(LectureSummaryError):
        generate_lecture_summary([chunk])


def test_transport_failure_raises_summary_error(network_guard: Mock) -> None:
    network_guard.side_effect = URLError("network failure")

    with pytest.raises(LectureSummaryError):
        generate_lecture_summary([CHUNK])
