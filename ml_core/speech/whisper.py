"""Fine-tuned Whisper for Model B (`speech_model_v1`, issue #48). Owner: Omar Negm.

Shared by training (`ml.speech.scripts.train`), evaluation (`ml.speech.scripts.evaluate`) and the worker
(`SPEECH_MODEL_VERSION=v1` -> `transcribe_v1`). The encoder is frozen during fine-tuning, so its outputs are
computed once per clip and the decoder is trained and decoded on them, attending only to the frames that hold
audio (`encoder_frames`). Decoding is greedy with Arabic and
transcribe forced and timestamps off, so zero-shot and fine-tuned models are scored the same way.
"""

import logging
import os
from functools import cache
from pathlib import Path

import numpy as np
import soundfile as sf
import torch
import yaml
from transformers import WhisperForConditionalGeneration, WhisperProcessor

from ml_core.schemas import Segment
from ml_core.speech.audio import TARGET_SAMPLE_RATE
from ml_core.text_normalize import normalize_for_training

LOGGER = logging.getLogger(__name__)
CONFIG_ENV = "SPEECH_MODEL_CONFIG"
DEFAULT_CONFIG = Path(__file__).resolve().parents[2] / "ml" / "speech" / "configs" / "predict_v1.yaml"
PREFIX_TOKENS = ("<|startoftranscript|>", "<|ar|>", "<|transcribe|>", "<|notimestamps|>")
MAX_DECODER_TOKENS = 448  # Whisper's decoder positions, prefix included
ENCODER_FRAMES = 1500  # 30 s at 50 frames per second
FRAMES_PER_SECOND = 50


def read_clip(audio_path: str, start_s: float = 0.0, end_s: float | None = None) -> np.ndarray:
    """Mono float32 samples at 16 kHz for [start_s, end_s) of a 16 kHz file."""
    info = sf.info(audio_path)
    if info.samplerate != TARGET_SAMPLE_RATE:
        raise ValueError(f"{audio_path}: expected {TARGET_SAMPLE_RATE} Hz, got {info.samplerate}")
    stop = None if end_s is None else int(round(end_s * TARGET_SAMPLE_RATE))
    samples, _ = sf.read(
        audio_path, start=int(round(start_s * TARGET_SAMPLE_RATE)), stop=stop, dtype="float32"
    )
    return samples.mean(axis=1) if samples.ndim == 2 else samples


@cache
def load_whisper(model_dir: str) -> tuple[WhisperProcessor, WhisperForConditionalGeneration]:
    """Processor and model in eval mode; `model_dir` is a local folder or a Hugging Face model ID."""
    torch.manual_seed(42)
    processor = WhisperProcessor.from_pretrained(model_dir)
    model = WhisperForConditionalGeneration.from_pretrained(model_dir).eval()
    return processor, model


def prefix_ids(processor: WhisperProcessor) -> list[int]:
    return processor.tokenizer.convert_tokens_to_ids(list(PREFIX_TOKENS))


@torch.no_grad()
def encode(
    processor: WhisperProcessor,
    model: WhisperForConditionalGeneration,
    clips: list[np.ndarray],
    use_bf16: bool = False,
) -> torch.Tensor:
    """Float32 encoder states (batch, 1500, d_model) for clips of at most 30 s; bfloat16 math if asked."""
    features = processor.feature_extractor(
        clips, sampling_rate=TARGET_SAMPLE_RATE, return_tensors="pt"
    ).input_features
    with torch.autocast("cpu", dtype=torch.bfloat16, enabled=use_bf16):
        return model.model.encoder(features).last_hidden_state.float()


def _suppress_mask(processor: WhisperProcessor, model: WhisperForConditionalGeneration) -> torch.Tensor:
    """Tokens never generated: Whisper's suppress list and every timestamp token."""
    vocab = model.config.vocab_size
    mask = torch.zeros(vocab, dtype=torch.bool)
    mask[list(model.generation_config.suppress_tokens or [])] = True
    mask[processor.tokenizer.convert_tokens_to_ids("<|notimestamps|>") :] = True
    return mask


def loop_start(tokens: list[int], max_period: int, max_repeats: int) -> int | None:
    """Where a decoding loop starts, or None.

    A loop is the tail of `tokens` repeating one cycle of at most `max_period` tokens more than `max_repeats`
    times. The returned index keeps the first copy of the cycle and drops the rest.
    """
    for period in range(1, max_period + 1):
        cycle, copies = tokens[-period:], 1
        while len(tokens) >= (copies + 1) * period:
            if tokens[-(copies + 1) * period : -copies * period] != cycle:
                break
            copies += 1
        if copies > max_repeats:
            return len(tokens) - (copies - 1) * period
    return None


def _append_step(
    rows: list[list[int]], token: torch.Tensor, active: list[int], eos: int, loop_stop: tuple[int, int]
) -> list[int]:
    """Add this step's token to each active row; returns the rows that just entered a loop."""
    looping = []
    for row in active:
        value = int(token[row])
        if value == eos:
            continue
        rows[row].append(value)
        if loop_stop[0] > 0 and loop_start(rows[row], *loop_stop) is not None:
            looping.append(row)
    return looping


@torch.no_grad()
def greedy_decode(
    processor: WhisperProcessor,
    model: WhisperForConditionalGeneration,
    states: torch.Tensor,
    max_new_tokens: int,
    loop_stop: tuple[int, int] = (0, 0),
) -> list[str]:
    """Greedy transcripts (not normalized) for a batch of encoder states.

    `loop_stop` is (longest cycle in tokens, most repeats allowed): a row repeating a cycle more often stops
    and keeps one copy of it. (0, 0) turns the check off.
    """
    eos = processor.tokenizer.eos_token_id
    max_new_tokens = min(max_new_tokens, MAX_DECODER_TOKENS - len(PREFIX_TOKENS))
    suppress = _suppress_mask(processor, model)
    begin_suppress = list(model.generation_config.begin_suppress_tokens or [])
    finished = torch.zeros(states.shape[0], dtype=torch.bool)
    rows: list[list[int]] = [[] for _ in range(states.shape[0])]
    step_input, cache_state = torch.tensor([prefix_ids(processor)] * states.shape[0]), None
    for step in range(max_new_tokens):
        out = model(
            encoder_outputs=(states,),
            decoder_input_ids=step_input,
            past_key_values=cache_state,
            use_cache=True,
        )
        logits = out.logits[:, -1, :].masked_fill(suppress, float("-inf"))
        if step == 0 and begin_suppress:
            logits[:, begin_suppress] = float("-inf")
        token = logits.argmax(dim=-1).masked_fill(finished, eos)
        active = (~finished).nonzero().flatten().tolist()
        finished |= token == eos
        finished[_append_step(rows, token, active, eos, loop_stop)] = True
        if finished.all():
            break
        step_input, cache_state = token[:, None], out.past_key_values
    if loop_stop[0] > 0:
        rows = [row[: loop_start(row, *loop_stop) or len(row)] for row in rows]
    return processor.tokenizer.batch_decode(rows, skip_special_tokens=True)


def encoder_frames(seconds: float, margin_frames: int) -> int:
    """Encoder frames that hold `seconds` of audio plus a margin; the decoder attends only to these."""
    return min(ENCODER_FRAMES, int(np.ceil(seconds * FRAMES_PER_SECOND)) + margin_frames)


def loop_limits(decoding: dict) -> tuple[int, int]:
    """(loop_max_period, loop_max_repeats) from a decoding config; missing keys turn the loop check off."""
    return int(decoding.get("loop_max_period", 0)), int(decoding.get("loop_max_repeats", 0))


def token_budget(seconds: float, tokens_per_second: float, extra_tokens: int) -> int:
    """Most tokens a clip of this length may produce; stops hallucination loops."""
    return int(seconds * tokens_per_second) + extra_tokens


def transcribe_clips_whisper(clips: list[np.ndarray], settings: dict) -> list[str]:
    """Normalized text per clip, in order, with the model and limits named in `settings`."""
    processor, model = load_whisper(str(settings["model_dir"]))
    texts: list[str] = []
    for start in range(0, len(clips), int(settings["batch_size"])):
        batch = clips[start : start + int(settings["batch_size"])]
        longest = max(len(clip) for clip in batch) / TARGET_SAMPLE_RATE
        budget = token_budget(longest, settings["max_tokens_per_second"], settings["extra_tokens"])
        use_bf16 = bool(settings.get("bf16", False))
        states = encode(processor, model, batch, use_bf16)[
            :, : encoder_frames(longest, settings["margin_frames"])
        ]
        with torch.autocast("cpu", dtype=torch.bfloat16, enabled=use_bf16):
            texts += greedy_decode(processor, model, states, budget, loop_limits(settings))
    return [normalize_for_training(text) for text in texts]


def read_settings(config_path: Path) -> dict:
    """predict_v1.yaml with `model_dir` resolved relative to the YAML file."""
    settings = yaml.safe_load(config_path.read_text(encoding="utf-8"))
    settings["model_dir"] = (config_path.parent / settings["model_dir"]).resolve()
    if not Path(settings["model_dir"]).is_dir():
        raise FileNotFoundError(f"speech model not found at {settings['model_dir']} (run dvc pull)")
    return settings


def transcribe_v1(audio_path: str) -> list[Segment]:
    """Model B contract with the fine-tuned Whisper: same VAD clips and Segment rows as the stub."""
    from ml_core.speech.predict import build_segments, speech_clips  # local: avoids an import cycle

    configured = os.environ.get(CONFIG_ENV, "").strip()
    settings = read_settings(Path(configured).absolute() if configured else DEFAULT_CONFIG)
    spans, clips = speech_clips(audio_path)
    segments = build_segments(spans, transcribe_clips_whisper(clips, settings))
    LOGGER.info("%s: %d segments (whisper v1)", audio_path, len(segments))
    return segments
