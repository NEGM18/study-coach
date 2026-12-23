// Deleting a student's account (audit row 13). The app asks the student to type a word to confirm;
// the API then removes what is theirs alone and the auth account itself.
//
// Every per-student table cascades from auth.users (profile, course memberships, quiz attempts,
// mastery, plan, sessions, exam dates, flashcard picks, notifications, usage), so deleting the
// auth user removes them. Lectures need care: a lecture a student uploaded to a class that has
// other members is the class's material (classmates study it, and with shared processing they
// may have uploaded the same file), so it stays with uploaded_by set to null. A lecture in a
// course where nobody else is a member is the student's own and is deleted with its stored file.

export const DELETE_CONFIRM_WORD = "DELETE";

export class InvalidDeleteRequest extends Error {}

export interface UploadedLecture {
  lecture_id: number;
  course_id: number;
  storage_path: string | null;
}

/** What account deletion needs from the database and storage. */
export interface AccountStore {
  /** Lectures the student uploaded, first or as a later upload of the same file. */
  uploadedLectures(uid: string): Promise<UploadedLecture[]>;
  /** Of these courses, the ones with at least one member other than the student. */
  sharedCourses(uid: string, courseIds: number[]): Promise<Set<number>>;
  deleteLectures(lectureIds: number[]): Promise<void>;
  /** Removes stored files; a failure here must not stop the deletion. */
  removeFiles(paths: string[]): Promise<void>;
  /** Files kept under the student's own prefix, such as unfinished upload parts. */
  ownFiles(uid: string): Promise<string[]>;
  deleteAuthUser(uid: string): Promise<void>;
}

export interface DeleteResult {
  deleted: true;
  deleted_lectures: number;
  kept_shared_lectures: number;
}

/** The body of `DELETE /me` must be `{ "confirm": "DELETE" }`, so a stray call deletes nothing. */
export function parseDeleteRequest(body: Record<string, unknown>): void {
  for (const key of Object.keys(body)) {
    if (key !== "confirm") throw new InvalidDeleteRequest(`Unknown field ${key}`);
  }
  if (body.confirm !== DELETE_CONFIRM_WORD) {
    throw new InvalidDeleteRequest(`confirm must be "${DELETE_CONFIRM_WORD}"`);
  }
}

/** Splits the student's uploads into lectures that are theirs alone and lectures their class keeps. */
export function splitLectures(
  lectures: UploadedLecture[],
  shared: Set<number>,
): { own: UploadedLecture[]; kept: UploadedLecture[] } {
  const unique = [...new Map(lectures.map((l) => [l.lecture_id, l])).values()];
  return {
    own: unique.filter((l) => !shared.has(l.course_id)),
    kept: unique.filter((l) => shared.has(l.course_id)),
  };
}

/** Deletes the student's own lectures and files, then the auth account (which cascades the rest). */
export async function deleteAccount(store: AccountStore, uid: string): Promise<DeleteResult> {
  const uploads = await store.uploadedLectures(uid);
  const shared = await store.sharedCourses(uid, [...new Set(uploads.map((l) => l.course_id))]);
  const { own, kept } = splitLectures(uploads, shared);
  if (own.length) await store.deleteLectures(own.map((l) => l.lecture_id));
  const files = [
    ...own.map((l) => l.storage_path).filter((p): p is string => !!p),
    ...(await store.ownFiles(uid).catch(() => [])),
  ];
  if (files.length) await store.removeFiles(files).catch(() => undefined);
  await store.deleteAuthUser(uid);
  return { deleted: true, deleted_lectures: own.length, kept_shared_lectures: kept.length };
}
