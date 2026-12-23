import { assertEquals } from "jsr:@std/assert@1";
import {
  isMissingFunction,
  lectureForStudent,
  newUploadResponse,
  sha256Hex,
  sharedUploadResponse,
} from "./shared_lectures.ts";

Deno.test("sha256Hex matches the known digest and is lowercase hex", async () => {
  const hash = await sha256Hex(new TextEncoder().encode("abc"));
  assertEquals(hash, "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad");
});

Deno.test("the same bytes always give the same hash, different bytes a different one", async () => {
  const a = await sha256Hex(new Uint8Array([1, 2, 3]));
  assertEquals(a, await sha256Hex(new Uint8Array([1, 2, 3])));
  assertEquals(a === (await sha256Hex(new Uint8Array([1, 2, 4]))), false);
});

Deno.test("a missing function (migration not applied) is recognised", () => {
  assertEquals(isMissingFunction({ code: "PGRST202", message: "Could not find the function" }), true);
  assertEquals(isMissingFunction({ code: "42883", message: "function does not exist" }), true);
  assertEquals(isMissingFunction({ message: "Could not find the function public.api_share_lecture" }), true);
  assertEquals(isMissingFunction({ code: "PT403", message: "Course membership required" }), false);
  assertEquals(isMissingFunction(null), false);
});

Deno.test("a finished class lecture is ready at once", () => {
  const body = sharedUploadResponse(
    { lecture_id: 7, job_id: 3, status: "done", title: "Lecture 3", is_shared: true, is_own_upload: false },
    "summary",
  );
  assertEquals(body, {
    lecture_id: 7, job_id: 3, status: "done", title: "Lecture 3", stage: "done", is_shared: true, is_own_upload: false,
  });
});

Deno.test("a class lecture still processing shows its job's stage", () => {
  const body = sharedUploadResponse({ lecture_id: 7, job_id: 3, status: "processing", title: "L" }, "topics");
  assertEquals(body.stage, "topics");
  assertEquals(body.is_shared, true);
  assertEquals(body.is_own_upload, false);
  assertEquals(sharedUploadResponse({ lecture_id: 7, status: "pending" }, null).stage, "queued");
});

Deno.test("a new upload says it is not shared", () => {
  assertEquals(newUploadResponse({ lecture_id: 1, job_id: 2, status: "pending" }), {
    lecture_id: 1, job_id: 2, status: "pending", stage: "queued", is_shared: false, is_own_upload: true,
  });
});

Deno.test("lecture rows say whether a classmate uploaded them, without exposing who", () => {
  const mine = lectureForStudent({ lecture_id: 1, uploaded_by: "u1", storage_path: "1/a.m4a" }, "u1");
  assertEquals(mine, { lecture_id: 1, shared_by_classmate: false });
  const theirs = lectureForStudent({ lecture_id: 2, uploaded_by: "u2" }, "u1");
  assertEquals(theirs, { lecture_id: 2, shared_by_classmate: true });
  assertEquals(lectureForStudent({ lecture_id: 3, uploaded_by: null }, "u1").shared_by_classmate, true);
  assertEquals(lectureForStudent({ lecture_id: 4 }, "u1"), { lecture_id: 4 });
});
