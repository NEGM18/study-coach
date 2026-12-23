// "Try again" for a lecture whose processing failed (audit row 19).
//
// A failed lecture keeps its uploaded file, so a retry starts the same job again from the first stage
// instead of asking the student to upload it again. Each lecture gets a few retries; after that the
// app asks for a clearer file, so a file that can never be read does not cost Gemini calls forever.

type Json = Record<string, unknown>;

/** Retries a student may start for one lecture before the app asks for a clearer file. */
export const MAX_LECTURE_RETRIES = 3;

export type RetryDecision =
  | { ok: true; retries: number }
  | { ok: false; status: 409 | 429; reason: "not_failed" | "retry_limit" };

/** Whether a retry may start, from the lecture's status and its job's payload. */
export function retryDecision(lectureStatus: string, payload: Json | null | undefined): RetryDecision {
  if (lectureStatus !== "failed") return { ok: false, status: 409, reason: "not_failed" };
  const done = Number(payload?.retries ?? 0);
  if (done >= MAX_LECTURE_RETRIES) return { ok: false, status: 429, reason: "retry_limit" };
  return { ok: true, retries: done + 1 };
}

/**
 * The job row update that puts a failed job back at the first stage.
 * `route` is where it runs: the Python worker picks up a "pending" job, this function a "running" one.
 */
export function retryJobUpdate(payload: Json | null | undefined, route: "worker" | "gemini", retries: number, at: string): Json {
  const kept = { ...(payload ?? {}) };
  delete kept.last_error;
  delete kept.fallbacks;
  // A retried lecture writes its summary and quiz again (index.ts writeSummary steps).
  delete kept.summary_written;
  return {
    status: route === "worker" ? "pending" : "running",
    error: null,
    // The worker gives up after its own max_tries; a retry gets the full count again.
    tries: 0,
    updated_at: at,
    payload: {
      ...kept,
      path: route,
      stage: "queued",
      stage_at: at,
      stage_errors: 0,
      lease: null,
      retries,
      retried_at: at,
      // The 25-minute give-up clock starts again from the retry, not from the first upload.
      gemini_at: at,
    },
  };
}

/** The body the app reads after a retry is accepted. */
export function retryResponse(lectureId: number, retries: number): Json {
  return {
    lecture_id: lectureId,
    status: "processing",
    stage: "queued",
    retries,
    retries_left: Math.max(0, MAX_LECTURE_RETRIES - retries),
  };
}
