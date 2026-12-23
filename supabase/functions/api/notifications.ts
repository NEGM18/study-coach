// Notifications (audit rows 2 and 3, migration 0016): the rules for GET /notifications and
// POST /notifications/read, kept apart from the database calls in index.ts so they can be unit
// tested with `deno test`.
//
// The database writes every notice (lecture ready or failed, plan updated, exam soon); the API only
// lists a student's own notices and marks them read. The app builds each notice's text from `kind`
// and `data`, in its own language.

export const DEFAULT_NOTICE_LIMIT = 50;
export const MAX_NOTICE_LIMIT = 100;
export const MAX_READ_IDS = 200;
export const NOTICE_KINDS = ["lecture_ready", "lecture_failed", "plan_updated", "exam_soon"] as const;
export const NOTICE_COLUMNS = "notification_id,kind,course_id,lecture_id,data,created_at,read_at";

type Json = Record<string, unknown>;

/** Bad input from the app; index.ts answers it with HTTP 422. */
export class InvalidNoticeInput extends Error {}

/** `?limit=` of GET /notifications: 1 to 100, 50 when absent. */
export function noticeLimit(value: string | null): number {
  if (value === null || value.trim() === "") return DEFAULT_NOTICE_LIMIT;
  const n = Number(value);
  if (!Number.isInteger(n) || n < 1 || n > MAX_NOTICE_LIMIT) {
    throw new InvalidNoticeInput(`limit must be between 1 and ${MAX_NOTICE_LIMIT}`);
  }
  return n;
}

/**
 * The body of POST /notifications/read: `{"notification_ids": [1, 2]}` marks those, `{}` (or no
 * ids) marks every unread notice. Returns null for "all".
 */
export function readNoticeIds(body: unknown): number[] | null {
  if (body === null || body === undefined) return null;
  if (typeof body !== "object" || Array.isArray(body)) throw new InvalidNoticeInput("Body must be an object");
  const record = body as Json;
  for (const key of Object.keys(record)) {
    if (key !== "notification_ids") throw new InvalidNoticeInput(`Unknown field ${key}`);
  }
  const ids = record.notification_ids;
  if (ids === undefined || ids === null) return null;
  if (!Array.isArray(ids) || ids.length === 0 || ids.length > MAX_READ_IDS) {
    throw new InvalidNoticeInput(`notification_ids must list 1 to ${MAX_READ_IDS} ids`);
  }
  for (const id of ids) {
    if (!Number.isSafeInteger(id) || (id as number) <= 0) {
      throw new InvalidNoticeInput("notification_ids must be positive integers");
    }
  }
  return [...new Set(ids as number[])];
}

/**
 * A notice row for the app. Drops kinds this API version doesn't know, notices of courses the
 * student has left (their lecture can't be opened any more) and keeps `data` an object.
 */
export function noticeForApp(row: Json, courseIds: Set<number>): Json | null {
  const kind = String(row.kind ?? "");
  if (!(NOTICE_KINDS as readonly string[]).includes(kind)) return null;
  const courseId = typeof row.course_id === "number" ? row.course_id : null;
  if (courseId !== null && !courseIds.has(courseId)) return null;
  const data = row.data && typeof row.data === "object" && !Array.isArray(row.data) ? row.data : {};
  return {
    notification_id: row.notification_id,
    kind,
    course_id: courseId,
    lecture_id: typeof row.lecture_id === "number" ? row.lecture_id : null,
    data,
    created_at: row.created_at,
    read_at: row.read_at ?? null,
    is_read: row.read_at !== null && row.read_at !== undefined,
  };
}

/** The list response: newest first, with how many are unread. */
export function noticeList(rows: Json[], courseIds: Set<number>, unreadCount: number): Json {
  const items: Json[] = [];
  for (const row of rows) {
    const item = noticeForApp(row, courseIds);
    if (item) items.push(item);
  }
  return { items, unread_count: Math.max(0, unreadCount), is_available: true };
}

/** What the app gets before migration 0016 is applied: an empty list, not an error. */
export function unavailableNoticeList(): Json {
  return { items: [], unread_count: 0, is_available: false };
}

/** True when the notifications table or its function doesn't exist yet (0016 not applied). */
export function isMissingNotices(error: { code?: string; message?: string } | null | undefined): boolean {
  if (!error) return false;
  if (["PGRST202", "PGRST205", "42P01", "42883"].includes(error.code ?? "")) return true;
  return /could not find the (function|table)|relation .* does not exist|function .* does not exist/i
    .test(error.message ?? "");
}
