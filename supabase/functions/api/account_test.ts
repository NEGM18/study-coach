// deno test supabase/functions/api/account_test.ts
import { assertEquals, assertRejects, assertThrows } from "jsr:@std/assert@1";
import {
  type AccountStore,
  deleteAccount,
  InvalidDeleteRequest,
  parseDeleteRequest,
  splitLectures,
  type UploadedLecture,
} from "./account.ts";

const uid = "00000000-0000-0000-0000-0000000000a1";

class FakeStore implements AccountStore {
  calls: string[] = [];
  constructor(
    private lectures: UploadedLecture[],
    private shared: number[],
    private failFiles = false,
    private failAuth = false,
  ) {}
  uploadedLectures() {
    return Promise.resolve(this.lectures);
  }
  sharedCourses(_uid: string, courseIds: number[]) {
    return Promise.resolve(new Set(courseIds.filter((id) => this.shared.includes(id))));
  }
  deleteLectures(ids: number[]) {
    this.calls.push(`lectures ${ids.join(",")}`);
    return Promise.resolve();
  }
  removeFiles(paths: string[]) {
    this.calls.push(`files ${paths.join(",")}`);
    return this.failFiles ? Promise.reject(new Error("storage down")) : Promise.resolve();
  }
  ownFiles(id: string) {
    return Promise.resolve([`uploads/${id}/part-1`]);
  }
  deleteAuthUser(id: string) {
    this.calls.push(`auth ${id}`);
    return this.failAuth ? Promise.reject(new Error("auth down")) : Promise.resolve();
  }
}

Deno.test("only the exact confirm word deletes", () => {
  parseDeleteRequest({ confirm: "DELETE" });
  assertThrows(() => parseDeleteRequest({}), InvalidDeleteRequest);
  assertThrows(() => parseDeleteRequest({ confirm: "delete" }), InvalidDeleteRequest);
  assertThrows(() => parseDeleteRequest({ confirm: true }), InvalidDeleteRequest);
  assertThrows(() => parseDeleteRequest({ confirm: "DELETE", user_id: "x" }), InvalidDeleteRequest);
});

Deno.test("a lecture in a class with other members stays, one in a solo course goes", () => {
  const lectures = [
    { lecture_id: 1, course_id: 10, storage_path: "10/a.m4a" },
    { lecture_id: 2, course_id: 20, storage_path: "20/b.pdf" },
    { lecture_id: 2, course_id: 20, storage_path: "20/b.pdf" },
  ];
  const { own, kept } = splitLectures(lectures, new Set([10]));
  assertEquals(own.map((l) => l.lecture_id), [2]);
  assertEquals(kept.map((l) => l.lecture_id), [1]);
});

Deno.test("deletes own lectures and files, then the auth account", async () => {
  const store = new FakeStore([
    { lecture_id: 1, course_id: 10, storage_path: "10/a.m4a" },
    { lecture_id: 2, course_id: 20, storage_path: "20/b.pdf" },
  ], [10]);
  const result = await deleteAccount(store, uid);
  assertEquals(result, { deleted: true, deleted_lectures: 1, kept_shared_lectures: 1 });
  assertEquals(store.calls, ["lectures 2", `files 20/b.pdf,uploads/${uid}/part-1`, `auth ${uid}`]);
});

Deno.test("a student with no uploads only loses the account", async () => {
  const store = new FakeStore([], []);
  const result = await deleteAccount(store, uid);
  assertEquals(result.deleted_lectures, 0);
  assertEquals(store.calls, [`files uploads/${uid}/part-1`, `auth ${uid}`]);
});

Deno.test("a storage failure does not stop the deletion, an auth failure does", async () => {
  const lectures = [{ lecture_id: 2, course_id: 20, storage_path: "20/b.pdf" }];
  const store = new FakeStore(lectures, [], true);
  assertEquals((await deleteAccount(store, uid)).deleted, true);
  await assertRejects(() => deleteAccount(new FakeStore(lectures, [], false, true), uid));
});
