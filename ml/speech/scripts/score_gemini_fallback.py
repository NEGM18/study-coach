"""Score the Gemini speech fallback against Model B on the same test clips (release gate, README 5.4).

The app transcribes with Gemini (`SPEECH_MODEL_VERSION=stub`) until speech_model_v1 beats it on the test
set. evaluate.py scores v1 on every test clip but only adds Gemini when GEMINI_API_KEY is set, and it needs
the full encoder cache from training. This script only needs the test clips, a key and v1's transcripts
(saved by evaluate.py, or decoded here): it picks the same seeded subset, transcribes it with Gemini
through `ml_core.speech.predict` (the code the worker runs), scores both with the same metrics and writes
a report with the gate verdict. Gemini transcripts are cached, so a rerun after a failure pays only for
the clips still missing.

Run:
    GEMINI_API_KEY=... python -m ml.speech.scripts.score_gemini_fallback \\
        --config ml/speech/configs/score_gemini.yaml
"""

import argparse
import json
import logging
import os
import time
from collections.abc import Callable
from pathlib import Path

import numpy as np
import pandas as pd
import soundfile as sf
import yaml

from ml.speech.scripts.speech_scores import category_table, error_categories, model_scores, score_table
from ml_core.speech.metrics import error_rates
from ml_core.speech.predict import _transcribe_clips

LOGGER = logging.getLogger(__name__)
V1 = "speech_model_v1"
GEMINI = "gemini_fallback"

Transcriber = Callable[[list[np.ndarray]], list[str]]


def pick_subset(manifest: Path, size: int, seed: int) -> pd.DataFrame:
    """The seeded random test clips both models are scored on."""
    rows = pd.read_json(manifest, lines=True)
    missing = {"audio_path", "text", "start_s", "end_s"} - set(rows.columns)
    if missing:
        raise SystemExit(f"{manifest}: missing columns {sorted(missing)}")
    return rows.sample(n=min(size, len(rows)), random_state=seed).reset_index(drop=True)


def read_cache(path: Path) -> dict[str, str]:
    """audio_path -> transcript from a JSONL cache; empty when the file does not exist."""
    if not path.exists():
        return {}
    with path.open(encoding="utf-8") as handle:
        return {row["audio_path"]: row["text"] for row in map(json.loads, handle)}


SAMPLE_RATE = 16000


def read_clip(audio_path: str, start_s: float, end_s: float) -> np.ndarray:
    """Mono float32 samples of [start_s, end_s) of a 16 kHz file (as `ml_core.speech.whisper.read_clip`,
    without loading Whisper, so scoring runs where only the speech extra is installed)."""
    if sf.info(audio_path).samplerate != SAMPLE_RATE:
        raise ValueError(f"{audio_path}: expected {SAMPLE_RATE} Hz")
    start, stop = int(round(start_s * SAMPLE_RATE)), int(round(end_s * SAMPLE_RATE))
    samples, _ = sf.read(audio_path, start=start, stop=stop, dtype="float32")
    return samples.mean(axis=1) if samples.ndim == 2 else samples


def clips_of(rows: pd.DataFrame) -> list[np.ndarray]:
    return [read_clip(r.audio_path, r.start_s, r.end_s) for r in rows.itertuples()]


def v1_texts(cfg: dict, rows: pd.DataFrame, decode: Transcriber) -> list[str]:
    """v1 transcripts: evaluate.py's saved ones where present, the rest decoded with [decode]."""
    path = Path(cfg["v1_predictions"])
    saved: dict[str, str] = {}
    if path.exists():
        table = pd.read_json(path, lines=True)
        if V1 in table.columns:
            saved = dict(zip(table["audio_path"], table[V1].fillna(""), strict=True))
    todo = rows[~rows["audio_path"].isin(saved)]
    if len(todo):
        LOGGER.info("%s: decoding %d clips with the model", V1, len(todo))
        saved |= dict(zip(todo["audio_path"], decode(clips_of(todo)), strict=True))
    return [saved[p] for p in rows["audio_path"]]


def gemini_texts(cfg: dict, rows: pd.DataFrame, transcribe: Transcriber) -> tuple[list[str], float]:
    """Gemini transcripts (cached by audio path) and the wall-clock seconds the new calls took."""
    cache_path = Path(cfg["gemini_cache"])
    cache = read_cache(cache_path)
    todo = rows[~rows["audio_path"].isin(cache)]
    seconds = 0.0
    if len(todo):
        LOGGER.info("%s: transcribing %d clips (%d cached)", GEMINI, len(todo), len(rows) - len(todo))
        started = time.perf_counter()
        texts = transcribe(clips_of(todo))
        seconds = time.perf_counter() - started
        if all(not text.strip() for text in texts):
            raise SystemExit("Gemini returned no text for any clip; check GEMINI_API_KEY and quota")
        new = dict(zip(todo["audio_path"], texts, strict=True))
        cache_path.parent.mkdir(parents=True, exist_ok=True)
        with cache_path.open("a", encoding="utf-8") as handle:
            for audio_path, text in new.items():
                handle.write(json.dumps({"audio_path": audio_path, "text": text}, ensure_ascii=False) + "\n")
        cache |= new
    return [cache[p] for p in rows["audio_path"]], seconds


def verdict(scores: dict[str, dict]) -> str:
    """The gate line: v1 replaces the fallback only if its CER is lower on the same clips."""
    v1, gemini = scores[V1], scores[GEMINI]
    better = v1["cer"] < gemini["cer"]
    outcome = (
        "**v1 beats the Gemini fallback** on this subset (the other gate rows still apply)"
        if better
        else "**v1 does NOT beat the Gemini fallback**: Gemini stays the default"
    )
    return (
        f"- Same {v1['clips']} clips: CER {v1['cer']:.3f} (v1) vs {gemini['cer']:.3f} (Gemini) -> {outcome}."
    )


def worst_differences(rows: pd.DataFrame, v1: list[str], gemini: list[str], count: int) -> list[str]:
    """Clips where the two models differ most, so a reader can see what each gets wrong."""
    gaps = [
        error_rates([r], [a])["cer"] - error_rates([r], [b])["cer"]
        for r, a, b in zip(rows["text"], v1, gemini, strict=True)
    ]
    order = np.argsort(np.abs(gaps))[::-1][:count]
    lines = ["| Clip | CER v1 - Gemini | Reference | v1 | Gemini |", "| --- | ---: | --- | --- | --- |"]
    for i in order:
        clip = Path(rows["audio_path"].iloc[i]).stem
        lines.append(f"| {clip} | {gaps[i]:+.2f} | {rows['text'].iloc[i]} | {v1[i]} | {gemini[i]} |")
    return lines


def build_report(cfg: dict, rows: pd.DataFrame, texts: dict[str, list[str]], rtf: dict[str, float]) -> str:
    references = rows["text"].tolist()
    scores = {name: model_scores(rows, hyp) for name, hyp in texts.items()}
    categories = {name: error_categories(references, hyp) for name, hyp in texts.items()}
    model = os.environ.get("GEMINI_MODEL", "gemini-2.5-flash")
    hours = float((rows["end_s"] - rows["start_s"]).sum() / 3600)
    lines = [
        "# Model B vs the Gemini fallback\n",
        "*Generated by `ml/speech/scripts/score_gemini_fallback.py`; do not edit by hand.*\n",
        f"{len(rows)} random clips (seed {cfg['seed']}) of the ArzEn test split, {hours:.2f} h. "
        f"Gemini model: `{model}`, called through `ml_core.speech.predict` as the worker does. "
        "CER and WER are corpus-level on `normalize_for_eval` text. Gemini's real-time factor is "
        "wall-clock seconds per audio second with the worker's parallel calls, network included "
        "(n/a when every clip came from the cache).\n",
        "## Scores\n",
        *score_table(scores, rtf),
        "\n## Gate\n",
        verdict(scores),
        "\n## Error categories\n",
        *category_table(categories, scores),
        f"\n## {cfg['error_examples']} clips where the models differ most\n",
        *worst_differences(rows, texts[V1], texts[GEMINI], cfg["error_examples"]),
    ]
    return "\n".join(lines) + "\n"


def compare(cfg: dict, decode_v1: Transcriber, transcribe_gemini: Transcriber) -> str:
    rows = pick_subset(Path(cfg["test_manifest"]), int(cfg["subset"]), int(cfg["seed"]))
    v1 = v1_texts(cfg, rows, decode_v1)
    gemini, seconds = gemini_texts(cfg, rows, transcribe_gemini)
    audio_seconds = float((rows["end_s"] - rows["start_s"]).sum())
    rtf = {GEMINI: seconds / audio_seconds} if seconds else {}
    return build_report(cfg, rows, {V1: v1, GEMINI: gemini}, rtf)


def main(argv: list[str] | None = None) -> None:
    parser = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter
    )
    parser.add_argument("--config", type=Path, default=Path("ml/speech/configs/score_gemini.yaml"))
    args = parser.parse_args(argv)
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s")
    cfg = yaml.safe_load(args.config.read_text(encoding="utf-8"))
    api_key = os.environ.get("GEMINI_API_KEY", "").strip()
    if not api_key:
        raise SystemExit("GEMINI_API_KEY is not set: the Gemini fallback cannot be scored")

    def decode_v1(clips: list[np.ndarray]) -> list[str]:
        # Loaded only when v1's saved transcripts are missing (needs the asr extra and the model).
        from ml_core.speech.whisper import read_settings, transcribe_clips_whisper

        return transcribe_clips_whisper(clips, read_settings(Path(cfg["v1_settings"])))

    report = compare(cfg, decode_v1, lambda clips: _transcribe_clips(clips, api_key))
    Path(cfg["output_md"]).write_text(report, encoding="utf-8")
    LOGGER.info("wrote %s", cfg["output_md"])


if __name__ == "__main__":
    main()
