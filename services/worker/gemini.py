"""Request and decode structured JSON from Gemini for worker tasks."""

import json
import logging
import os
import re
import urllib.error
import urllib.request
from collections.abc import Callable, Iterator
from contextlib import contextmanager
from contextvars import ContextVar
from typing import Any

GEMINI_URL = "https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent"
DEFAULT_GEMINI_MODEL = "gemini-3.5-flash-lite"


LOGGER = logging.getLogger(__name__)

UsageSink = Callable[[dict[str, object]], None]
_usage_sink: ContextVar[UsageSink | None] = ContextVar("gemini_usage_sink", default=None)


class GeminiError(RuntimeError):
    """Gemini did not supply a usable structured response."""


@contextmanager
def track_usage(sink: UsageSink) -> Iterator[None]:
    """Send the token counts of every Gemini call made inside the block to `sink` (cost tracking)."""
    token = _usage_sink.set(sink)
    try:
        yield
    finally:
        _usage_sink.reset(token)


def usage_row(model: str, payload: Any) -> dict[str, object]:
    """Model and token counts of one response, as a public.llm_calls row without its owner."""
    meta = payload.get("usageMetadata") if isinstance(payload, dict) else None
    meta = meta if isinstance(meta, dict) else {}

    def count(key: str) -> int:
        value = meta.get(key)
        return int(value) if isinstance(value, int | float) and value > 0 else 0

    return {
        "model": model,
        "input_tokens": count("promptTokenCount"),
        "output_tokens": count("candidatesTokenCount") + count("thoughtsTokenCount"),
    }


def _report_usage(model: str, payload: Any) -> None:
    sink = _usage_sink.get()
    if sink is None:
        return
    try:
        sink(usage_row(model, payload))
    except Exception:  # noqa: BLE001 - cost tracking must never fail a lecture
        LOGGER.warning("Gemini usage not recorded", exc_info=True)


def generate_json(
    *,
    instruction: str,
    source: dict[str, object],
    response_schema: dict[str, object],
    max_output_tokens: int = 1024,
    temperature: float | None = None,
) -> object:
    """Send one request and return JSON from the completed candidate."""
    api_key = os.environ.get("GEMINI_API_KEY", "").strip()
    if not api_key:
        raise GeminiError("GEMINI_API_KEY is required for generation")
    model = os.environ.get("GEMINI_MODEL", "").strip() or DEFAULT_GEMINI_MODEL
    if not re.fullmatch(r"[a-zA-Z0-9][a-zA-Z0-9._-]*", model):
        raise GeminiError("GEMINI_MODEL must be a bare model ID")

    body = {
        "systemInstruction": {"parts": [{"text": instruction}]},
        "contents": [{"role": "user", "parts": [{"text": json.dumps(source, ensure_ascii=False)}]}],
        "generationConfig": {
            "responseMimeType": "application/json",
            "responseJsonSchema": response_schema,
            "maxOutputTokens": max_output_tokens,
            **({} if temperature is None else {"temperature": temperature}),
        },
    }
    request = urllib.request.Request(
        GEMINI_URL.format(model=model),
        data=json.dumps(body, ensure_ascii=False).encode("utf-8"),
        headers={"Content-Type": "application/json", "x-goog-api-key": api_key},
        method="POST",
    )
    try:
        with urllib.request.urlopen(request, timeout=30) as response:
            payload = json.load(response)
    except urllib.error.HTTPError as exc:
        raise GeminiError(f"Gemini request failed with HTTP {exc.code}") from exc
    except OSError as exc:
        raise GeminiError("Could not reach Gemini") from exc
    except (json.JSONDecodeError, UnicodeDecodeError) as exc:
        raise GeminiError("Gemini returned an invalid response") from exc

    _report_usage(model, payload)
    return _decode_json(payload)


def _decode_json(payload: Any) -> object:
    try:
        candidate = payload["candidates"][0]
        if candidate.get("finishReason") != "STOP":
            raise GeminiError("Gemini did not complete the response")
        parts = candidate["content"]["parts"]
        text = "".join(part["text"] for part in parts if "text" in part and not part.get("thought"))
        return json.loads(text)
    except (KeyError, TypeError, IndexError, AttributeError) as exc:
        raise GeminiError("Gemini returned no structured response") from exc
    except json.JSONDecodeError as exc:
        raise GeminiError("Gemini returned invalid JSON") from exc
