"""Tests for segment-type labelling and the transcription retries (no network: Gemini is mocked)."""

import io
import json
import urllib.error
from typing import Any
from unittest.mock import patch

import numpy as np
import pytest

from ml_core.schemas import Segment
from ml_core.speech import predict, segment_type
from ml_core.speech.segment_type import (
    BATCH_SIZE,
    SegmentLabelError,
    content_segments,
    label_segments,
    label_segments_offline,
)


def _segments(texts: list[str]) -> list[Segment]:
    return [Segment(start_s=float(i), end_s=float(i) + 1, text=text) for i, text in enumerate(texts)]


def _gemini_payload(items: list[dict[str, Any]], finish: str = "STOP") -> io.BytesIO:
    body = {"candidates": [{"finishReason": finish, "content": {"parts": [{"text": json.dumps(items)}]}}]}
    return io.BytesIO(json.dumps(body).encode())


def _reply_with(labels_for: dict[int, str] | None = None):
    """Fake urlopen: label every unit in the request CONTENT, except ids in labels_for."""
    calls: list[list[dict[str, Any]]] = []

    def fake_urlopen(request: Any, timeout: float) -> io.BytesIO:
        units = json.loads(json.loads(request.data)["contents"][0]["parts"][0]["text"])
        calls.append(units)
        overrides = labels_for or {}
        return _gemini_payload([{"id": u["id"], "label": overrides.get(u["id"], "CONTENT")} for u in units])

    return fake_urlopen, calls


def test_offline_fallback_keeps_every_segment() -> None:
    labels = label_segments_offline(["ايه", "معايا طيب", "the cache keeps recent blocks close to the cpu"])

    assert labels == ["CONTENT", "CONTENT", "CONTENT"]


def test_label_segments_without_key_uses_the_fallback(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.delenv("GEMINI_API_KEY", raising=False)

    assert label_segments(_segments(["طيب", "the scheduler picks the next process"])) == [
        "CONTENT",
        "CONTENT",
    ]


def test_label_segments_batches_in_order_and_keeps_each_label() -> None:
    texts = [f"unit {i} about memory paging" for i in range(BATCH_SIZE + 5)]
    fake, calls = _reply_with({1: "ADMIN", 3: "STUDENT"})

    with patch.object(segment_type.urllib.request, "urlopen", side_effect=fake):
        labels = label_segments(_segments(texts), api_key="test-key")

    assert [len(batch) for batch in calls] == [BATCH_SIZE, 5]
    assert calls[1][0]["text"] == texts[BATCH_SIZE]
    assert labels[:4] == ["CONTENT", "ADMIN", "CONTENT", "STUDENT"]
    assert labels[BATCH_SIZE + 1] == "ADMIN"  # ids restart at 0 in every batch
    assert len(labels) == len(texts)


@pytest.mark.parametrize(
    ("items", "finish"),
    [
        ([{"id": 0, "label": "CONTENT"}], "STOP"),  # one unit missing
        ([{"id": 0, "label": "LECTURE"}, {"id": 1, "label": "CONTENT"}], "STOP"),  # unknown type
        ([{"id": 0, "label": "CONTENT"}, {"id": 1, "label": "CONTENT"}], "MAX_TOKENS"),
    ],
)
def test_incomplete_or_invalid_gemini_labels_raise(items: list[dict[str, Any]], finish: str) -> None:
    with (
        patch.object(segment_type.urllib.request, "urlopen", return_value=_gemini_payload(items, finish)),
        pytest.raises(SegmentLabelError),
    ):
        label_segments(_segments(["first unit text here", "second unit text here"]), api_key="test-key")


def test_gemini_http_error_raises() -> None:
    error = urllib.error.HTTPError("url", 403, "forbidden", {}, None)
    with (
        patch.object(segment_type.urllib.request, "urlopen", side_effect=error),
        pytest.raises(SegmentLabelError, match="HTTP 403"),
    ):
        label_segments(_segments(["some lecture text"]), api_key="test-key")


def test_content_segments_keeps_content_in_order() -> None:
    segments = _segments(["a", "b", "c"])

    assert content_segments(segments, ["CONTENT", "ADMIN", "CONTENT"]) == [segments[0], segments[2]]
    with pytest.raises(ValueError, match="3 segments but 2 labels"):
        content_segments(segments, ["CONTENT", "ADMIN"])


def test_transcription_retries_rate_limits_then_succeeds() -> None:
    busy = urllib.error.HTTPError("url", 429, "busy", {}, None)
    with (
        patch.object(predict, "_gemini_text", side_effect=[busy, "Cache ال hit"]) as gemini,
        patch.object(predict.time, "sleep") as sleep,
    ):
        texts = predict._transcribe_clips([np.zeros(16_000, dtype=np.float32)], api_key="test-key")

    assert texts == ["cache ال hit"]  # normalized: English lowercased
    assert gemini.call_count == 2
    sleep.assert_called_once_with(predict.RETRY_BASE_SECONDS)


@pytest.mark.parametrize("error_code", [400, 503])
def test_transcription_fails_loudly_instead_of_leaving_a_gap(error_code: int) -> None:
    error = urllib.error.HTTPError("url", error_code, "error", {}, None)
    with (
        patch.object(predict, "_gemini_text", side_effect=error) as gemini,
        patch.object(predict.time, "sleep"),
        pytest.raises(RuntimeError, match=f"HTTP {error_code}"),
    ):
        predict._transcribe_clips([np.zeros(16_000, dtype=np.float32)], api_key="test-key")

    assert gemini.call_count == (1 if error_code == 400 else predict.MAX_ATTEMPTS)


def test_transcription_keeps_clip_order_with_parallel_requests() -> None:
    clips = [np.full(10, i, dtype=np.float32) for i in range(9)]
    with patch.object(predict, "_gemini_text", side_effect=lambda clip, key: f"clip {int(clip[0])}"):
        texts = predict._transcribe_clips(clips, api_key="test-key")

    assert texts == [f"clip {i}" for i in range(9)]
