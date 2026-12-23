import { assertEquals } from "jsr:@std/assert@1";
import { MAX_LECTURE_RETRIES, retryDecision, retryJobUpdate, retryResponse } from "./lecture_retry.ts";

const AT = "2026-12-23T16:00:00.000Z";

Deno.test("only a failed lecture can be tried again", () => {
  assertEquals(retryDecision("processing", {}), { ok: false, status: 409, reason: "not_failed" });
  assertEquals(retryDecision("done", {}), { ok: false, status: 409, reason: "not_failed" });
  assertEquals(retryDecision("failed", null), { ok: true, retries: 1 });
  assertEquals(retryDecision("failed", { retries: 1 }), { ok: true, retries: 2 });
});

Deno.test("after the last retry the app is told to upload a clearer file", () => {
  assertEquals(retryDecision("failed", { retries: MAX_LECTURE_RETRIES }), {
    ok: false,
    status: 429,
    reason: "retry_limit",
  });
});

Deno.test("a retry puts the job back at the first stage and keeps the file details", () => {
  const update = retryJobUpdate(
    { stage: "failed", media: "audio/mp4", lease: "x", stage_errors: 2, last_error: "boom", path: "gemini" },
    "gemini",
    1,
    AT,
  );
  assertEquals(update.status, "running");
  assertEquals(update.error, null);
  assertEquals(update.tries, 0);
  const payload = update.payload as Record<string, unknown>;
  assertEquals(payload.stage, "queued");
  assertEquals(payload.media, "audio/mp4");
  assertEquals(payload.lease, null);
  assertEquals(payload.stage_errors, 0);
  assertEquals(payload.retries, 1);
  assertEquals(payload.gemini_at, AT);
  assertEquals("last_error" in payload, false);
});

Deno.test("a worker retry goes back to the worker's queue", () => {
  const update = retryJobUpdate({ path: "gemini" }, "worker", 2, AT);
  assertEquals(update.status, "pending");
  assertEquals((update.payload as Record<string, unknown>).path, "worker");
});

Deno.test("the response says how many retries are left", () => {
  assertEquals(retryResponse(7, 1), { lecture_id: 7, status: "processing", stage: "queued", retries: 1, retries_left: 2 });
  assertEquals(retryResponse(7, 5).retries_left, 0);
});

Deno.test("a retry writes the summary again instead of skipping to the quiz", () => {
  const update = retryJobUpdate({ summary_written: true, file_uri: "f" }, "gemini", 1, AT);
  const payload = update.payload as Record<string, unknown>;
  assertEquals(payload.summary_written, undefined);
  assertEquals(payload.file_uri, "f");
});
