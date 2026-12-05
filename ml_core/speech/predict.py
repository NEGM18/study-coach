"""Model B contract. Owner: Omar Negm (issue #5).

Week 1 stub: Gemini audio transcription per VAD clip.
The fine-tuned Whisper replaces it later; Gemini stays as the fallback.
Without GEMINI_API_KEY (CI, offline) it returns the speech segments with empty text.
Clips are sent MAX_PARALLEL_CLIPS at a time and retried on rate limits, server errors and timeouts;
a clip that still fails raises, so a lecture is never saved with a silent gap.
"""

import base64
import io
import json
import logging
import os
import re
import time
import urllib.error
import urllib.request
from concurrent.futures import ThreadPoolExecutor

import numpy as np
import soundfile as sf

from ml_core.schemas import Segment
from ml_core.speech.audio import (
    MAX_CLIP_SECONDS,
    MIN_CLIP_SECONDS,
    TARGET_SAMPLE_RATE,
    detect_speech,
    load_audio,
    merge_short_spans,
    normalize_loudness,
    split_long_spans,
)
from ml_core.text_normalize import normalize_for_training

LOGGER = logging.getLogger(__name__)
MAX_ATTEMPTS = 3  # per clip; then the whole transcription fails, so no part of a lecture goes missing
RETRY_BASE_SECONDS = 2.0  # waits 2 s, then 4 s
MAX_PARALLEL_CLIPS = 4  # Gemini requests in flight per recording
RETRYABLE_HTTP = frozenset({408, 429, 500, 502, 503, 504})
GEMINI_URL = "https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent"
DEFAULT_GEMINI_MODEL = "gemini-2.5-flash"
PROMPT = (
    "Transcribe this Egyptian university lecture clip verbatim. Write Arabic words in Arabic script "
    "and English words in Latin script, exactly as spoken. Do not translate, correct grammar or convert "
    "dialect to MSA. Return only the transcript, or nothing if there is no speech."
)


def transcribe(audio_path: str) -> list[Segment]:
    """Ordered, normalized segments for one recording."""
    samples = normalize_loudness(load_audio(audio_path))
    max_len = int(MAX_CLIP_SECONDS * TARGET_SAMPLE_RATE)
    min_len = int(MIN_CLIP_SECONDS * TARGET_SAMPLE_RATE)
    spans = merge_short_spans(split_long_spans(detect_speech(samples), max_len), min_len, max_len)
    api_key = os.environ.get("GEMINI_API_KEY", "")
    texts = _transcribe_clips([samples[start:end] for start, end in spans], api_key)
    segments = [
        Segment(
            start_s=start / TARGET_SAMPLE_RATE,
            end_s=end / TARGET_SAMPLE_RATE,
            text=text,
            has_english=bool(re.search(r"[a-z]", text)),
        )
        for (start, end), text in zip(spans, texts, strict=True)
    ]
    LOGGER.info("%s: %d segments (gemini=%s)", audio_path, len(segments), bool(api_key))
    return segments


def _transcribe_clips(clips: list[np.ndarray], api_key: str) -> list[str]:
    """Normalized text per clip, in order; empty strings without an API key."""
    if not api_key:
        return [""] * len(clips)
    with ThreadPoolExecutor(max_workers=MAX_PARALLEL_CLIPS) as pool:
        raw = list(pool.map(lambda clip: _gemini_text_with_retry(clip, api_key), clips))
    return [normalize_for_training(text) for text in raw]


def _gemini_text_with_retry(clip: np.ndarray, api_key: str) -> str:
    for attempt in range(1, MAX_ATTEMPTS + 1):
        try:
            return _gemini_text(clip, api_key)
        except urllib.error.HTTPError as exc:
            if exc.code not in RETRYABLE_HTTP or attempt == MAX_ATTEMPTS:
                raise RuntimeError(f"Gemini transcription failed with HTTP {exc.code}") from exc
            LOGGER.warning("Gemini HTTP %d on attempt %d; retrying", exc.code, attempt)
        except OSError as exc:  # timeouts and dropped connections
            if attempt == MAX_ATTEMPTS:
                raise RuntimeError("Could not reach Gemini for transcription") from exc
            LOGGER.warning("Gemini unreachable on attempt %d; retrying", attempt)
        time.sleep(RETRY_BASE_SECONDS * 2 ** (attempt - 1))
    raise AssertionError("unreachable")


def _gemini_text(clip: np.ndarray, api_key: str) -> str:
    buffer = io.BytesIO()
    sf.write(buffer, clip, TARGET_SAMPLE_RATE, format="FLAC", subtype="PCM_16")
    audio = base64.b64encode(buffer.getvalue()).decode()
    body = {
        "contents": [
            {"parts": [{"text": PROMPT}, {"inline_data": {"mime_type": "audio/flac", "data": audio}}]}
        ]
    }
    model = os.environ.get("GEMINI_MODEL", DEFAULT_GEMINI_MODEL)
    request = urllib.request.Request(
        GEMINI_URL.format(model=model),
        data=json.dumps(body).encode(),
        headers={"Content-Type": "application/json", "x-goog-api-key": api_key},
    )
    with urllib.request.urlopen(request, timeout=60) as response:
        payload = json.load(response)
    parts = payload.get("candidates", [{}])[0].get("content", {}).get("parts", [])
    return " ".join(part.get("text", "") for part in parts).strip()
