"""W3-16: the worker speed report flags RTF and RAM against their limits."""

import pytest

pytest.importorskip("torch")

from ml.speech.scripts.measure_worker import Timing, report  # noqa: E402


def test_report_passes_within_limits_and_fails_outside() -> None:
    timings = [Timing("a.m4a", 600, 240, 1500), Timing("b.m4a", 400, 160, 1800)]
    text = report(timings, "v1", 0.5, 2048)
    assert "| a.m4a | 600 | 240 | 0.400 | 1500 |" in text
    assert "Overall RTF **0.400** (target <= 0.5): pass" in text
    assert "Peak RAM **1800 MB** (limit 2048 MB): pass" in text

    slow = report([Timing("c.m4a", 100, 80, 2500)], "v1", 0.5, 2048)
    assert "0.800** (target <= 0.5): FAIL" in slow and "2500 MB** (limit 2048 MB): FAIL" in slow


def test_zero_length_audio_is_infinite_rtf() -> None:
    assert Timing("empty.m4a", 0, 1, 10).rtf == float("inf")
