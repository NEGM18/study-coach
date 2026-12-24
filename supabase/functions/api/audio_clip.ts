// One part of a recording for Gemini. The file is uploaded once; `audio_metadata` offsets tell Gemini to
// read only that part, so a long lecture is not sent (and paid for) again with every 10-minute window.

type Json = Record<string, unknown>;

const SLACK_S = 5; // how far a model's times may stray outside the part

const offset = (seconds: number) => `${Math.round(Math.max(0, seconds) * 1000) / 1000}s`;

/** The uploaded file cut to [start, end) seconds. */
export function clipPart(file: Json, start: number, end: number): Json {
  return { ...file, audio_metadata: { start_offset: offset(start), end_offset: offset(end) } };
}

/** True when Gemini refused the request itself (HTTP 400), as a model that can't cut audio would. */
export function isClipRefused(error: unknown): boolean {
  return /: 400\b/.test(String(error));
}

/**
 * Seconds to add to every time in a part's transcript so it counts from the start of the recording.
 * The prompt asks for times within the part, but a model may answer with times in the whole recording.
 */
export function timeShift(times: Array<{ start: number; end: number }>, start: number, end: number): number {
  const known = times.filter((t) => Number.isFinite(t.start));
  if (start <= 0 || !known.length) return start;
  const first = Math.min(...known.map((t) => t.start));
  const last = Math.max(...known.map((t) => (Number.isFinite(t.end) ? t.end : t.start)));
  const isWithinPart = first < start - SLACK_S || last <= end - start + SLACK_S;
  return isWithinPart ? start : 0;
}
