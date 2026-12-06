"""Score Model B on the held-out test split (issues #49, #50).

For each model: corpus CER and WER (`normalize_for_eval` on both sides), the same split into code-switched and
Arabic-only clips, English-word recall, an automated error-category count (replaces the manual 30-clip
listening check) and the real-time factor measured end to end from the audio file. The Gemini stub is scored
on a seeded subset when GEMINI_API_KEY is set; otherwise the report says it was not run.

Run:
    python -m ml.speech.scripts.evaluate --config ml/speech/configs/evaluate.yaml
"""

import argparse
import logging
import os
import re
import time
from pathlib import Path

import numpy as np
import pandas as pd
import torch
import yaml

from ml.speech.scripts.train import check_cache_complete
from ml_core.speech.metrics import error_rates
from ml_core.speech.predict import _transcribe_clips
from ml_core.speech.whisper import (
    encoder_frames,
    greedy_decode,
    load_whisper,
    loop_limits,
    read_clip,
    token_budget,
    transcribe_clips_whisper,
)
from ml_core.text_normalize import normalize_for_eval, normalize_for_training

LOGGER = logging.getLogger(__name__)
LATIN = re.compile(r"[a-z]")
GEMINI = "gemini_stub"


def decode_cached(cfg: dict, model_dir: str, trim: bool, rows: pd.DataFrame, store: np.memmap) -> list[str]:
    """Normalized transcripts for every cached test clip, decoded in length-sorted batches."""
    processor, model = load_whisper(model_dir)
    decoding, durations = cfg["decoding"], (rows["end_s"] - rows["start_s"]).to_numpy()
    order = np.argsort(durations, kind="stable")
    texts: dict[int, str] = {}
    size = int(decoding["batch_size"])
    for start in range(0, len(order), size):
        index = sorted(order[start : start + size].tolist())
        longest = float(durations[index].max())
        frames = encoder_frames(longest, decoding["margin_frames"]) if trim else store.shape[1]
        states = torch.from_numpy(np.asarray(store[index, :frames], dtype=np.float32))
        budget = token_budget(longest, decoding["max_tokens_per_second"], decoding["extra_tokens"])
        with torch.autocast("cpu", dtype=torch.bfloat16, enabled=cfg["bf16"]):
            batch_texts = greedy_decode(processor, model, states, budget, loop_limits(decoding))
        texts |= dict(zip(index, batch_texts, strict=True))
        if (start // size) % 20 == 0:
            LOGGER.info("%s: %d / %d clips decoded", model_dir, start + len(index), len(order))
    return [normalize_for_training(texts[i]) for i in range(len(rows))]


def gemini_predictions(cfg: dict, rows: pd.DataFrame) -> dict[int, str]:
    """Gemini transcripts for a seeded subset of test clips, keyed by row; empty without a key."""
    api_key = os.environ.get("GEMINI_API_KEY", "").strip()
    if not api_key:
        LOGGER.warning("GEMINI_API_KEY not set: the Gemini stub is not scored")
        return {}
    subset = rows.sample(n=min(cfg["gemini_stub"]["subset"], len(rows)), random_state=cfg["seed"])
    clips = [read_clip(r.audio_path, r.start_s, r.end_s) for r in subset.itertuples()]
    return dict(zip(subset.index, _transcribe_clips(clips, api_key), strict=True))


def english_recall(references: list[str], hypotheses: list[str]) -> float:
    """Share of English (Latin-script) reference words that appear in the transcript of the same clip."""
    found = total = 0
    for reference, hypothesis in zip(references, hypotheses, strict=True):
        hyp_words = set(normalize_for_eval(hypothesis).split())
        english = [w for w in normalize_for_eval(reference).split() if LATIN.search(w)]
        found, total = found + sum(w in hyp_words for w in english), total + len(english)
    return found / max(total, 1)


def error_categories(references: list[str], hypotheses: list[str]) -> dict[str, int]:
    """Clip-level problems a listener would flag, counted automatically."""
    refs = [normalize_for_eval(r) for r in references]
    hyps = [normalize_for_eval(h) for h in hypotheses]
    pairs = list(zip(refs, hyps, strict=True))
    return {
        "empty_output": sum(not h for _, h in pairs),
        "hallucination_2x_words": sum(len(h.split()) > 2 * max(len(r.split()), 1) + 2 for r, h in pairs),
        "english_lost": sum(bool(LATIN.search(r)) and not LATIN.search(h) for r, h in pairs),
        "english_invented": sum(not LATIN.search(r) and bool(LATIN.search(h)) for r, h in pairs),
        "exact_match": sum(r == h for r, h in pairs),
    }


def model_scores(rows: pd.DataFrame, hypotheses: list[str]) -> dict[str, float]:
    references = rows["text"].tolist()
    switched = rows["text"].map(lambda t: bool(LATIN.search(t))).to_numpy()
    scores = error_rates(references, hypotheses)
    for name, mask in (("codeswitch", switched), ("arabic_only", ~switched)):
        refs = [r for r, keep in zip(references, mask, strict=True) if keep]
        hyps = [h for h, keep in zip(hypotheses, mask, strict=True) if keep]
        part = error_rates(refs, hyps) if refs else {"cer": float("nan"), "wer": float("nan")}
        scores |= {f"{name}_cer": part["cer"], f"{name}_wer": part["wer"]}
    return scores | {"english_recall": english_recall(references, hypotheses), "clips": len(rows)}


def real_time_factor(cfg: dict, model_cfg: dict, rows: pd.DataFrame) -> float:
    """Processing seconds per audio second, from the audio file (encoder included), batch size 1."""
    sample = rows.sample(n=min(cfg["speed"]["clips"], len(rows)), random_state=cfg["seed"])
    settings = {**cfg["decoding"], "model_dir": model_cfg["model_dir"], "bf16": cfg["bf16"], "batch_size": 1}
    if not model_cfg["trim"]:
        settings["margin_frames"] = 1500
    clips = [read_clip(r.audio_path, r.start_s, r.end_s) for r in sample.itertuples()]
    transcribe_clips_whisper(clips[:1], settings)  # load the model before timing
    started = time.perf_counter()
    transcribe_clips_whisper(clips, settings)
    return (time.perf_counter() - started) / float((sample["end_s"] - sample["start_s"]).sum())


def score_table(scores: dict[str, dict], rtf: dict[str, float]) -> list[str]:
    lines = [
        "| Model | Clips | CER | WER | CER code-switched | CER Arabic-only | English-word recall "
        "| Real-time factor |",
        "| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |",
    ]
    for name, s in scores.items():
        speed = f"{rtf[name]:.3f}" if name in rtf else "n/a"
        lines.append(
            f"| {name} | {s['clips']} | {s['cer']:.3f} | {s['wer']:.3f} | {s['codeswitch_cer']:.3f} "
            f"| {s['arabic_only_cer']:.3f} | {s['english_recall']:.3f} | {speed} |"
        )
    return lines


def category_table(categories: dict[str, dict[str, int]], scores: dict[str, dict]) -> list[str]:
    keys = ["exact_match", "empty_output", "hallucination_2x_words", "english_lost", "english_invented"]
    lines = [
        "| Model | " + " | ".join(keys) + " | word subs | word dels | word ins |",
        "| --- |" + " ---: |" * (len(keys) + 3),
    ]
    for name, counts in categories.items():
        s = scores[name]
        cells = [str(counts[k]) for k in keys] + [
            str(s["substitutions"]),
            str(s["deletions"]),
            str(s["insertions"]),
        ]
        lines.append(f"| {name} | " + " | ".join(cells) + " |")
    return lines


def worst_examples(rows: pd.DataFrame, hypotheses: list[str], count: int) -> list[str]:
    cers = [error_rates([r], [h])["cer"] for r, h in zip(rows["text"], hypotheses, strict=True)]
    worst = np.argsort(cers)[::-1][:count]
    lines = ["| Clip | CER | Reference | speech_model_v1 |", "| --- | ---: | --- | --- |"]
    for i in worst:
        clip = Path(rows["audio_path"].iloc[i]).stem
        lines.append(f"| {clip} | {cers[i]:.2f} | {rows['text'].iloc[i]} | {hypotheses[i]} |")
    return lines


def gate_lines(scores: dict[str, dict]) -> list[str]:
    v1, zero = scores["speech_model_v1"], scores["whisper_small_zero_shot"]
    lines = [
        f"- v1 vs zero-shot Whisper-small (all {v1['clips']} clips): "
        f"CER {v1['cer']:.3f} vs {zero['cer']:.3f} "
        f"-> {'better' if v1['cer'] < zero['cer'] else 'NOT better'}."
    ]
    if GEMINI in scores:
        sub_v1, stub = scores["speech_model_v1 (Gemini subset)"], scores[GEMINI]
        verdict = (
            "beats the stub"
            if sub_v1["cer"] < stub["cer"]
            else "does NOT beat the stub: Gemini stays the default"
        )
        lines.append(
            f"- v1 vs Gemini stub (same {stub['clips']} clips): "
            f"CER {sub_v1['cer']:.3f} vs {stub['cer']:.3f} -> {verdict}."
        )
    else:
        lines.append(
            "- v1 vs Gemini stub: **not run** (no GEMINI_API_KEY). "
            "The stub stays the default until it is scored."
        )
    return lines


def build_report(
    cfg: dict, rows: pd.DataFrame, scores: dict, categories: dict, rtf: dict, v1_text: list[str]
) -> str:
    switched = rows["text"].map(lambda t: bool(LATIN.search(t))).mean()
    hours = float((rows["end_s"] - rows["start_s"]).sum() / 3600)
    lines = [
        "# Model B evaluation: speech_model_v1\n",
        "*Generated by `ml/speech/scripts/evaluate.py`; do not edit by hand.*\n",
        f"Test split: ArzEn official test speakers (never seen in training): "
        f"{len(rows)} clips, {hours:.2f} h, "
        f"{switched:.0%} code-switched, {rows['speaker_id'].nunique()} speakers. Interviews, not lectures.\n",
        "CER and WER are corpus-level on `normalize_for_eval` text. Real-time factor: processing seconds per "
        "audio second on this CPU (4 cores, bfloat16), batch size 1, from the audio file.\n",
        "## Scores\n",
        *score_table(scores, rtf),
        "\n## Gate\n",
        *gate_lines(scores),
        "\n## Automated error categories (replaces the 30-clip listening check)\n",
        "Counted over every clip, not listened to. `english_lost`: the reference has English but the "
        "transcript has none; `english_invented`: the opposite; `hallucination_2x_words`: more than "
        "twice the reference words.\n",
        *category_table(categories, scores),
        f"\n## Worst {cfg['error_examples']} speech_model_v1 clips\n",
        *worst_examples(rows, v1_text, cfg["error_examples"]),
    ]
    return "\n".join(lines) + "\n"


def evaluate(cfg: dict) -> str:
    cache = Path(cfg["encoder_cache_dir"])
    rows = pd.read_json(cache / "test.jsonl", lines=True)
    check_cache_complete(cfg, "test", len(rows))
    store = np.memmap(cache / "test.f16", dtype=np.float16, mode="r").reshape(len(rows), 1500, -1)
    predictions = {
        name: decode_cached(cfg, m["model_dir"], m["trim"], rows, store) for name, m in cfg["models"].items()
    }
    scores = {name: model_scores(rows, texts) for name, texts in predictions.items()}
    categories = {name: error_categories(rows["text"].tolist(), texts) for name, texts in predictions.items()}
    gemini = gemini_predictions(cfg, rows)
    if gemini:
        subset = rows.loc[list(gemini)]
        scores[GEMINI] = model_scores(subset, list(gemini.values()))
        categories[GEMINI] = error_categories(subset["text"].tolist(), list(gemini.values()))
        scores["speech_model_v1 (Gemini subset)"] = model_scores(
            subset, [predictions["speech_model_v1"][i] for i in gemini]
        )
    rtf = {name: real_time_factor(cfg, m, rows) for name, m in cfg["models"].items()}
    out = rows[["audio_path", "text"]].assign(**predictions)
    if gemini:
        out[GEMINI] = pd.Series(gemini)
    out.to_json(cfg["predictions"], orient="records", lines=True, force_ascii=False)
    return build_report(cfg, rows, scores, categories, rtf, predictions["speech_model_v1"])


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--config", type=Path, default=Path("ml/speech/configs/evaluate.yaml"))
    args = parser.parse_args()
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s")
    cfg = yaml.safe_load(args.config.read_text(encoding="utf-8"))
    torch.manual_seed(cfg["seed"])
    Path(cfg["output_md"]).write_text(evaluate(cfg), encoding="utf-8")
    LOGGER.info("wrote %s", cfg["output_md"])


if __name__ == "__main__":
    main()
