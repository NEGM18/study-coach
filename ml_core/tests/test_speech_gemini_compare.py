"""Tests for the Gemini-fallback-vs-v1 scorer with made-up clips and fake transcribers."""

import json
from pathlib import Path

import numpy as np
import pandas as pd
import pytest
import soundfile as sf

from ml.speech.scripts import score_gemini_fallback as scorer

# Made-up clips: (reference, what v1 says, what Gemini says).
CLIPS = [
    ("ال cache بيخزن اخر blocks", "ال cache بيخزن اخر blocks", "الكاش بيخزن اخر بلوكس"),
    ("يعني ايه miss", "يعني ايه miss", "يعني ايه ميس"),
    ("لما يحصل miss بنروح لل memory", "لما يحصل miss بنروح memory", "لما يحصل miss بنروح لل memory"),
    ("الميدترم الاسبوع الجاي", "الميدترم الاسبوع الجاي", "الميد ترم الاسبوع الجاي"),
]


def _setup(tmp_path: Path, *, with_saved_v1: bool) -> dict:
    rows = []
    for index, (text, _, _) in enumerate(CLIPS):
        path = tmp_path / f"clip_{index}.flac"
        sf.write(path, np.zeros(16000, dtype=np.float32), 16000)
        rows.append({"audio_path": str(path), "text": text, "start_s": 0.0, "end_s": 1.0, "speaker_id": "S1"})
    manifest = tmp_path / "test.jsonl"
    pd.DataFrame(rows).to_json(manifest, orient="records", lines=True, force_ascii=False)
    predictions = tmp_path / "eval_predictions_v1.jsonl"
    if with_saved_v1:
        saved = pd.DataFrame(rows)[["audio_path", "text"]].assign(speech_model_v1=[c[1] for c in CLIPS])
        saved.to_json(predictions, orient="records", lines=True, force_ascii=False)
    return {
        "seed": 42,
        "subset": 10,
        "test_manifest": str(manifest),
        "v1_predictions": str(predictions),
        "gemini_cache": str(tmp_path / "gemini.jsonl"),
        "error_examples": 2,
    }


def _by_path(cfg: dict, column: int):
    """A fake transcriber that answers each clip from CLIPS (clips arrive in subset order)."""
    rows = scorer.pick_subset(Path(cfg["test_manifest"]), cfg["subset"], cfg["seed"])
    answers = {row.text: CLIPS[[c[0] for c in CLIPS].index(row.text)][column] for row in rows.itertuples()}
    calls: list[int] = []

    def transcribe(clips: list[np.ndarray]) -> list[str]:
        calls.append(len(clips))
        todo = rows[~rows["audio_path"].isin(scorer.read_cache(Path(cfg["gemini_cache"])))]
        if column == 1:
            todo = rows
        return [answers[text] for text in todo["text"]][: len(clips)]

    return transcribe, calls


def test_report_scores_both_models_on_the_same_clips(tmp_path: Path) -> None:
    cfg = _setup(tmp_path, with_saved_v1=True)
    gemini, calls = _by_path(cfg, 2)

    report = scorer.compare(cfg, lambda clips: pytest.fail("v1 was saved"), gemini)

    assert "| speech_model_v1 | 4 |" in report
    assert "| gemini_fallback | 4 |" in report
    assert "v1 beats the Gemini fallback" in report
    assert calls == [4]


def test_gemini_answers_are_cached_between_runs(tmp_path: Path) -> None:
    cfg = _setup(tmp_path, with_saved_v1=True)
    gemini, calls = _by_path(cfg, 2)
    scorer.compare(cfg, lambda clips: [], gemini)

    scorer.compare(cfg, lambda clips: [], lambda clips: pytest.fail("all clips were cached"))

    cached = [json.loads(line) for line in Path(cfg["gemini_cache"]).read_text(encoding="utf-8").splitlines()]
    assert len(cached) == 4
    assert calls == [4]


def test_v1_is_decoded_when_no_predictions_were_saved(tmp_path: Path) -> None:
    cfg = _setup(tmp_path, with_saved_v1=False)
    v1, v1_calls = _by_path(cfg, 1)
    gemini, _ = _by_path(cfg, 2)

    report = scorer.compare(cfg, v1, gemini)

    assert v1_calls == [4]
    assert "| speech_model_v1 | 4 |" in report


def test_empty_gemini_output_stops_instead_of_scoring(tmp_path: Path) -> None:
    cfg = _setup(tmp_path, with_saved_v1=True)

    with pytest.raises(SystemExit, match="no text"):
        scorer.compare(cfg, lambda clips: [], lambda clips: [""] * len(clips))
    assert not Path(cfg["gemini_cache"]).exists()


def test_the_gate_keeps_gemini_when_v1_is_worse() -> None:
    scores = {"speech_model_v1": {"cer": 0.3, "clips": 300}, "gemini_fallback": {"cer": 0.2, "clips": 300}}

    assert "does NOT beat the Gemini fallback" in scorer.verdict(scores)


def test_runs_only_with_a_key(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.delenv("GEMINI_API_KEY", raising=False)

    with pytest.raises(SystemExit, match="GEMINI_API_KEY"):
        scorer.main(["--config", "ml/speech/configs/score_gemini.yaml"])
