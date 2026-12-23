// deno test supabase/functions/api/notifications_test.ts
import { assertEquals, assertThrows } from "jsr:@std/assert@1";
import {
  DEFAULT_NOTICE_LIMIT,
  InvalidNoticeInput,
  isMissingNotices,
  noticeForApp,
  noticeLimit,
  noticeList,
  readNoticeIds,
  unavailableNoticeList,
} from "./notifications.ts";

const ready = {
  notification_id: 7,
  kind: "lecture_ready",
  course_id: 2,
  lecture_id: 41,
  data: { lecture_title: "Lecture 7" },
  created_at: "2026-12-23T15:00:00Z",
  read_at: null,
};

Deno.test("noticeLimit defaults to 50 and keeps 1 to 100", () => {
  assertEquals(noticeLimit(null), DEFAULT_NOTICE_LIMIT);
  assertEquals(noticeLimit(""), DEFAULT_NOTICE_LIMIT);
  assertEquals(noticeLimit("10"), 10);
  assertEquals(noticeLimit("100"), 100);
  for (const bad of ["0", "101", "2.5", "ten", "-3"]) assertThrows(() => noticeLimit(bad), InvalidNoticeInput);
});

Deno.test("readNoticeIds: no ids means all, ids are checked and deduplicated", () => {
  assertEquals(readNoticeIds(null), null);
  assertEquals(readNoticeIds({}), null);
  assertEquals(readNoticeIds({ notification_ids: null }), null);
  assertEquals(readNoticeIds({ notification_ids: [3, 1, 3] }), [3, 1]);
  assertThrows(() => readNoticeIds({ notification_ids: [] }), InvalidNoticeInput);
  assertThrows(() => readNoticeIds({ notification_ids: [0] }), InvalidNoticeInput);
  assertThrows(() => readNoticeIds({ notification_ids: ["1"] }), InvalidNoticeInput);
  assertThrows(() => readNoticeIds({ notification_ids: [1.5] }), InvalidNoticeInput);
  assertThrows(
    () => readNoticeIds({ notification_ids: Array.from({ length: 201 }, (_, i) => i + 1) }),
    InvalidNoticeInput,
  );
  assertThrows(() => readNoticeIds({ all: true }), InvalidNoticeInput);
  assertThrows(() => readNoticeIds([1, 2]), InvalidNoticeInput);
  assertThrows(() => readNoticeIds("all"), InvalidNoticeInput);
});

Deno.test("noticeForApp keeps the app's fields and says whether it was read", () => {
  assertEquals(noticeForApp(ready, new Set([2])), { ...ready, is_read: false });
  const read = noticeForApp({ ...ready, read_at: "2026-12-23T16:00:00Z" }, new Set([2]));
  assertEquals(read?.is_read, true);
});

Deno.test("noticeForApp drops unknown kinds and courses the student left", () => {
  assertEquals(noticeForApp({ ...ready, kind: "promo" }, new Set([2])), null);
  assertEquals(noticeForApp(ready, new Set([3])), null);
  // A notice with no course (none today) is kept.
  assertEquals(noticeForApp({ ...ready, course_id: null }, new Set())?.course_id, null);
});

Deno.test("noticeForApp turns a broken data field into an empty object", () => {
  assertEquals(noticeForApp({ ...ready, data: "x" }, new Set([2]))?.data, {});
  assertEquals(noticeForApp({ ...ready, data: [1] }, new Set([2]))?.data, {});
});

Deno.test("noticeList filters rows and never reports a negative unread count", () => {
  const list = noticeList([ready, { ...ready, notification_id: 8, course_id: 9 }], new Set([2]), -1);
  assertEquals((list.items as unknown[]).length, 1);
  assertEquals(list.unread_count, 0);
  assertEquals(list.is_available, true);
  assertEquals(unavailableNoticeList(), { items: [], unread_count: 0, is_available: false });
});

Deno.test("isMissingNotices spots a database without migration 0016", () => {
  assertEquals(isMissingNotices({ code: "PGRST205", message: "Could not find the table" }), true);
  assertEquals(isMissingNotices({ code: "PGRST202" }), true);
  assertEquals(isMissingNotices({ message: 'relation "public.notifications" does not exist' }), true);
  assertEquals(isMissingNotices({ code: "23505", message: "duplicate key" }), false);
  assertEquals(isMissingNotices(null), false);
});
