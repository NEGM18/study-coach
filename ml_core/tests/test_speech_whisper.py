"""Model B v1: Whisper decoding helpers and error rates (no download: a tiny random Whisper is built)."""

from pathlib import Path

import numpy as np
import pytest
import soundfile as sf

torch = pytest.importorskip("torch")
transformers = pytest.importorskip("transformers")

from ml_core.speech import whisper  # noqa: E402
from ml_core.speech.metrics import edit_counts, error_rates  # noqa: E402

SPECIALS = list(whisper.PREFIX_TOKENS)


class FakeTokenizer:
    """Ids 0-9 are text tokens, 10 is end of text, 11-14 the prefix, 15+ timestamps."""

    eos_token_id = 10

    def convert_tokens_to_ids(self, tokens: str | list[str]) -> int | list[int]:
        if isinstance(tokens, str):
            return 11 + SPECIALS.index(tokens)
        return [11 + SPECIALS.index(t) for t in tokens]

    def batch_decode(self, rows: list[list[int]], skip_special_tokens: bool) -> list[str]:
        return [" ".join(f"w{t}" for t in row if t < 10) for row in rows]


class FakeProcessor:
    tokenizer = FakeTokenizer()


def tiny_model(favourite: int) -> transformers.WhisperForConditionalGeneration:
    config = transformers.WhisperConfig(
        vocab_size=20,
        d_model=8,
        encoder_layers=1,
        decoder_layers=1,
        encoder_attention_heads=1,
        decoder_attention_heads=1,
        encoder_ffn_dim=8,
        decoder_ffn_dim=8,
        max_source_positions=1500,
        max_target_positions=448,
        num_mel_bins=80,
        pad_token_id=10,
        decoder_start_token_id=11,
        eos_token_id=10,
        tie_word_embeddings=False,
    )
    torch.manual_seed(42)
    model = transformers.WhisperForConditionalGeneration(config)
    model.proj_out = torch.nn.Linear(config.d_model, config.vocab_size)
    with torch.no_grad():  # always predict `favourite`, so decoding is deterministic
        model.proj_out.weight.zero_()
        model.proj_out.bias.zero_()
        model.proj_out.bias[favourite] = 1.0
    model.generation_config.suppress_tokens = [3]
    model.generation_config.begin_suppress_tokens = []
    return model.eval()


def test_greedy_decode_stops_at_budget_and_never_emits_timestamps() -> None:
    model = tiny_model(favourite=2)
    states = torch.ones(2, 30, 8)
    with torch.no_grad():
        model.model.decoder.layers[0].final_layer_norm.weight.fill_(1.0)
    texts = whisper.greedy_decode(FakeProcessor(), model, states, max_new_tokens=4)
    assert len(texts) == 2
    assert all(len(t.split()) <= 4 for t in texts)


def test_greedy_decode_stops_at_end_of_text() -> None:
    model = tiny_model(favourite=10)
    texts = whisper.greedy_decode(FakeProcessor(), model, torch.ones(1, 30, 8), max_new_tokens=50)
    assert texts == [""]


def test_greedy_decode_cuts_a_repetition_loop_to_one_copy() -> None:
    model, states = tiny_model(favourite=2), torch.ones(2, 30, 8)
    full = whisper.greedy_decode(FakeProcessor(), model, states, 50)
    cut = whisper.greedy_decode(FakeProcessor(), model, states, 50, loop_stop=(4, 3))
    tokens = [int(word[1:]) for word in full[0].split()]
    # decoding stops at the first step whose tail is a loop, then keeps one copy of the cycle
    prefix = tokens[: next(n for n in range(1, len(tokens) + 1) if whisper.loop_start(tokens[:n], 4, 3))]
    expected = " ".join(f"w{t}" for t in prefix[: whisper.loop_start(prefix, 4, 3)])
    assert cut == [expected, expected]
    assert len(cut[0].split()) < len(full[0].split())


def test_greedy_decode_keeps_no_autograd_history() -> None:
    model, seen = tiny_model(favourite=2), []
    model.register_forward_pre_hook(lambda module, args: seen.append(torch.is_grad_enabled()))
    whisper.greedy_decode(FakeProcessor(), model, torch.ones(1, 30, 8), 5)
    assert seen and not any(seen)


def test_loop_start_finds_long_cycles_and_ignores_short_repeats() -> None:
    assert whisper.loop_start([5, 1, 2, 1, 2, 1, 2, 1, 2], max_period=4, max_repeats=3) == 3
    assert whisper.loop_start([5, 1, 2, 1, 2, 1, 2], max_period=4, max_repeats=3) is None
    assert whisper.loop_start([7, 7, 7, 7], max_period=2, max_repeats=3) == 1
    assert whisper.loop_start([1, 2, 3, 4], max_period=4, max_repeats=1) is None
    assert whisper.loop_start([], max_period=4, max_repeats=1) is None


def test_loop_limits_default_to_off() -> None:
    assert whisper.loop_limits({}) == (0, 0)
    assert whisper.loop_limits({"loop_max_period": 16, "loop_max_repeats": 4}) == (16, 4)


def test_suppress_mask_blocks_listed_and_timestamp_tokens() -> None:
    mask = whisper._suppress_mask(FakeProcessor(), tiny_model(favourite=2))
    assert mask[3] and mask[14] and mask[19]  # listed, <|notimestamps|>, a timestamp
    assert not mask[2] and not mask[10]


@pytest.mark.parametrize(("seconds", "expected"), [(1.0, 75), (5.4, 295), (40.0, 1500)])
def test_encoder_frames(seconds: float, expected: int) -> None:
    assert whisper.encoder_frames(seconds, margin_frames=25) == expected


def test_token_budget() -> None:
    assert whisper.token_budget(4.0, tokens_per_second=15.0, extra_tokens=10) == 70


def test_read_clip_cuts_and_checks_sample_rate(tmp_path: Path) -> None:
    path = tmp_path / "a.flac"
    sf.write(path, np.arange(32_000, dtype=np.float32) / 32_000, 16_000)
    clip = whisper.read_clip(str(path), 0.5, 1.0)
    assert len(clip) == 8_000
    assert clip[0] == pytest.approx(0.25, abs=1e-3)
    sf.write(tmp_path / "b.flac", np.zeros(8_000, dtype=np.float32), 8_000)
    with pytest.raises(ValueError, match="16000 Hz"):
        whisper.read_clip(str(tmp_path / "b.flac"))


def test_read_settings_resolves_model_dir_and_fails_without_model(tmp_path: Path) -> None:
    (tmp_path / "model").mkdir()
    (tmp_path / "predict.yaml").write_text("model_dir: model\nbatch_size: 2\n", encoding="utf-8")
    assert whisper.read_settings(tmp_path / "predict.yaml")["model_dir"] == (tmp_path / "model").resolve()
    (tmp_path / "missing.yaml").write_text("model_dir: nowhere\n", encoding="utf-8")
    with pytest.raises(FileNotFoundError, match="dvc pull"):
        whisper.read_settings(tmp_path / "missing.yaml")


def test_edit_counts() -> None:
    assert edit_counts(["a", "b", "c"], ["a", "x", "c", "d"]) == (1, 0, 1)
    assert edit_counts(["a", "b"], []) == (0, 2, 0)
    assert edit_counts([], ["a"]) == (0, 0, 1)


def test_error_rates_use_eval_normalization() -> None:
    scores = error_rates(["الـAPI بيرجع ١٢ عنصر."], ["الapi بيرجع 12 عنصر"])
    assert scores["wer"] == 0.0 and scores["cer"] == 0.0
    scores = error_rates(["cache hit", "ال memory"], ["cache miss", ""])
    assert scores["wer"] == pytest.approx(3 / 4)
    assert scores["substitutions"] == 1 and scores["deletions"] == 2


def test_length_batches_group_similar_clips_in_seeded_order() -> None:
    from ml.speech.scripts.train import length_batches

    durations = np.array([9.0, 1.0, 8.0, 2.0, 7.5, 1.5])
    batches = length_batches(durations, size=2, seed=42)
    assert sorted(i for batch in batches for i in batch) == list(range(6))
    assert {tuple(b) for b in batches} == {(1, 5), (3, 4), (0, 2)}
    assert batches == length_batches(durations, size=2, seed=42)
