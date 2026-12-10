"""Measure Model B speed and memory as the worker runs it (W3-16).

For each recording: audio length, wall time of transcribe(), real-time factor and the process's
peak resident memory. Writes a Markdown table for the speech gate.

Run:
    python -m ml.speech.scripts.measure_worker --config ml/speech/configs/measure_worker.yaml
"""

import argparse
import logging
import resource
import sys
import time
from dataclasses import dataclass
from pathlib import Path

import yaml

from ml_core.registry import get_predictor, resolve_version
from ml_core.speech.audio import TARGET_SAMPLE_RATE, load_audio

LOGGER = logging.getLogger(__name__)


@dataclass(frozen=True)
class Timing:
    name: str
    audio_s: float
    wall_s: float
    peak_mb: float

    @property
    def rtf(self) -> float:
        return self.wall_s / self.audio_s if self.audio_s else float("inf")


def peak_rss_mb() -> float:
    """Peak resident memory of this process so far (ru_maxrss is KiB on Linux, bytes on macOS)."""
    peak = resource.getrusage(resource.RUSAGE_SELF).ru_maxrss
    return peak / (1024 * 1024) if sys.platform == "darwin" else peak / 1024


def measure(paths: list[str]) -> list[Timing]:
    transcribe = get_predictor("speech")
    timings = []
    for path in paths:
        audio_s = len(load_audio(path)) / TARGET_SAMPLE_RATE
        start = time.perf_counter()
        segments = transcribe(path)
        wall_s = time.perf_counter() - start
        timings.append(Timing(Path(path).name, audio_s, wall_s, peak_rss_mb()))
        LOGGER.info("%s: %d segments, %.1f s audio in %.1f s", path, len(segments), audio_s, wall_s)
    return timings


def report(timings: list[Timing], version: str, rtf_target: float, ram_limit_mb: float) -> str:
    """Markdown table plus pass/fail against the RTF target and the worker's RAM."""
    audio = sum(t.audio_s for t in timings)
    overall = sum(t.wall_s for t in timings) / audio if audio else float("inf")
    peak = max((t.peak_mb for t in timings), default=0.0)
    rtf_ok = "pass" if overall <= rtf_target else "FAIL"
    ram_ok = "pass" if peak <= ram_limit_mb else "FAIL"
    rows = [
        f"| {t.name} | {t.audio_s:.0f} | {t.wall_s:.0f} | {t.rtf:.3f} | {t.peak_mb:.0f} |" for t in timings
    ]
    lines = [
        f"# Model B on the worker: SPEECH_MODEL_VERSION={version}",
        "",
        "| Recording | Audio (s) | Wall (s) | RTF | Peak RAM (MB) |",
        "| --- | --- | --- | --- | --- |",
        *rows,
        "",
        f"- Overall RTF **{overall:.3f}** (target <= {rtf_target}): {rtf_ok}",
        f"- Peak RAM **{peak:.0f} MB** (limit {ram_limit_mb:.0f} MB): {ram_ok}",
    ]
    return "\n".join(lines) + "\n"


def main() -> None:
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(name)s: %(message)s")
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--config", type=Path, required=True)
    cfg = yaml.safe_load(parser.parse_args().config.read_text(encoding="utf-8"))
    timings = measure([str(p) for p in cfg["audio_paths"]])
    text = report(timings, resolve_version("speech"), float(cfg["rtf_target"]), float(cfg["ram_limit_mb"]))
    Path(cfg["output_md"]).write_text(text, encoding="utf-8")
    LOGGER.info("wrote %s", cfg["output_md"])


if __name__ == "__main__":
    main()
