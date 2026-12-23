// Shared processing for a class (gap F10, migration 0011).
//
// When a student uploads a lecture file that a classmate in the same course already uploaded, the
// API hands back the class's lecture instead of storing and processing the file again: it is ready at
// once when the first upload is done, or follows the same job while that one is still running. Only
// the content is shared (transcript, summary, quiz, flashcards); quiz attempts, mastery and study
// plans stay per student. A duplicate is the exact same bytes (SHA-256), same course, same source type.

type Json = Record<string, unknown>;

/** Lowercase hex SHA-256 of the uploaded bytes. */
export async function sha256Hex(bytes: Uint8Array<ArrayBuffer>): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", bytes);
  return Array.from(new Uint8Array(digest), (b) => b.toString(16).padStart(2, "0")).join("");
}

/** True when the database has no such function yet (migration 0011 not applied): fall back to the old call. */
export function isMissingFunction(error: { code?: string; message?: string } | null | undefined): boolean {
  if (!error) return false;
  if (error.code === "PGRST202" || error.code === "42883") return true;
  return /could not find the function|function .* does not exist/i.test(error.message ?? "");
}

/** The upload response for a lecture the class already has. `jobStage` is its job's stage, if any. */
export function sharedUploadResponse(shared: Json, jobStage: string | null): Json {
  const status = String(shared.status ?? "pending");
  let stage = jobStage ?? "queued";
  if (status === "done") stage = "done";
  if (status === "failed") stage = "failed";
  return {
    lecture_id: shared.lecture_id,
    job_id: shared.job_id ?? null,
    status,
    title: shared.title ?? "",
    stage,
    is_shared: true,
    is_own_upload: shared.is_own_upload === true,
  };
}

/** The upload response for a new lecture, with the sharing fields the app reads. */
export function newUploadResponse(queued: Json): Json {
  return { ...queued, stage: "queued", is_shared: false, is_own_upload: true };
}

/** A lecture row for the app: drops who uploaded it, keeps only whether a classmate did. */
export function lectureForStudent(row: Json, uid: string): Json {
  const { storage_path: _path, uploaded_by: uploadedBy, ...rest } = row;
  if (uploadedBy === undefined) return rest;
  return { ...rest, shared_by_classmate: uploadedBy !== uid };
}
