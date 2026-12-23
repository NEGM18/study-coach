"""Scores shared by the Model B evaluators (evaluate.py, score_gemini_fallback.py).

Kept apart from evaluate.py so scoring needs no Whisper or torch: CER and WER from `ml_core.speech.metrics`,
split into code-switched and Arabic-only clips, English-word recall and automated error categories.
"""

import re

import pandas as pd

from ml_core.speech.metrics import error_rates
from ml_core.text_normalize import normalize_for_eval

LATIN = re.compile(r"[a-z]")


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
