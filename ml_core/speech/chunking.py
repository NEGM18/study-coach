"""Group transcribed segments into lecture chunks for Model C (issue #38). Owner: Omar Negm.

Consecutive CONTENT segments are joined until a chunk reaches `max_words` or spans `max_seconds`, so a chunk
holds about one slide's worth of speech. Limits come from ml/speech/configs/chunking.yaml.
"""

import re
from dataclasses import dataclass

from ml_core.schemas import Chunk, Lang, Segment

ARABIC = re.compile(r"[؀-ۿ]")
LATIN = re.compile(r"[A-Za-z]")


@dataclass(frozen=True)
class TimedChunk:
    """A lecture chunk, with where it starts and ends in the recording when it came from speech."""

    chunk: Chunk
    start_s: float | None  # None for chunks from slides
    end_s: float | None


def text_lang(text: str) -> Lang:
    """'mixed' with both scripts, 'en' with Latin only, otherwise 'ar'."""
    has_arabic, has_latin = bool(ARABIC.search(text)), bool(LATIN.search(text))
    if has_arabic and has_latin:
        return "mixed"
    return "en" if has_latin else "ar"


def segments_to_chunks(
    segments: list[Segment], course_id: int, lecture_id: int, settings: dict
) -> list[TimedChunk]:
    """Join non-empty segments, in order, into chunks of at most max_words words or max_seconds seconds."""
    groups: list[list[Segment]] = []
    for segment in (s for s in segments if s.text.strip()):
        current = groups[-1] if groups else []
        words = sum(len(s.text.split()) for s in current) + len(segment.text.split())
        is_full = current and (
            words > settings["max_words"] or segment.end_s - current[0].start_s > settings["max_seconds"]
        )
        if not current or is_full:
            groups.append([segment])
        else:
            current.append(segment)
    chunks = []
    for index, group in enumerate(groups, start=1):
        text = " ".join(s.text.strip() for s in group)
        chunk = Chunk(
            chunk_id=f"l{lecture_id}_a{index:04d}",
            course_id=course_id,
            lecture_id=lecture_id,
            text=text,
            lang=text_lang(text),
        )
        chunks.append(TimedChunk(chunk=chunk, start_s=group[0].start_s, end_s=group[-1].end_s))
    return chunks
