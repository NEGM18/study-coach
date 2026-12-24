import { assertEquals } from "jsr:@std/assert@1";
import { clipPart, isClipRefused, timeShift } from "./audio_clip.ts";

const FILE = { file_data: { mime_type: "audio/mp4", file_uri: "files/abc" } };

Deno.test("a part names the uploaded file and only its own seconds", () => {
  assertEquals(clipPart(FILE, 600, 1200), {
    file_data: { mime_type: "audio/mp4", file_uri: "files/abc" },
    audio_metadata: { start_offset: "600s", end_offset: "1200s" },
  });
  assertEquals(clipPart(FILE, 1200, 1234.56789).audio_metadata, { start_offset: "1200s", end_offset: "1234.568s" });
});

Deno.test("times within the part are moved to the recording's clock", () => {
  assertEquals(timeShift([{ start: 0, end: 30 }, { start: 560, end: 598 }], 1200, 1800), 1200);
});

Deno.test("times already on the recording's clock stay as they are", () => {
  assertEquals(timeShift([{ start: 1201, end: 1230 }, { start: 1760, end: 1799 }], 1200, 1800), 0);
});

Deno.test("a part re-asked from inside the first window is told apart by where it ends", () => {
  assertEquals(timeShift([{ start: 120, end: 150 }, { start: 470, end: 499 }], 100, 600), 100); // silence first
  assertEquals(timeShift([{ start: 100, end: 130 }, { start: 570, end: 599 }], 100, 600), 0);
});

Deno.test("missing times and the first window need no guess", () => {
  assertEquals(timeShift([{ start: NaN, end: NaN }], 600, 1200), 600);
  assertEquals(timeShift([{ start: 3, end: 20 }], 0, 600), 0);
});

Deno.test("only a refused request falls back to the whole file", () => {
  assertEquals(isClipRefused(new Error("Gemini failed: gemini-x: 400 {\"error\": ...}")), true);
  assertEquals(isClipRefused(new Error("Gemini failed: gemini-x: 503 overloaded")), false);
  assertEquals(isClipRefused(new Error("Gemini failed: gemini-x: TimeoutError")), false);
});
