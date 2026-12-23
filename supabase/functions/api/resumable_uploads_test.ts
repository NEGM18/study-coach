import { assertEquals, assertRejects } from "jsr:@std/assert@1";
import {
  completedLecture,
  joinParts,
  markCompleted,
  newTicket,
  partLength,
  type PartStore,
  partsTotal,
  putPart,
  readTicket,
  removeUpload,
  signTicket,
  sweepExpired,
  UploadError,
  uploadFolder,
  uploadState,
} from "./resumable_uploads.ts";

const KEY = "test-service-key";
const NOW = 1_800_000_000;

/** In-memory bucket with folder listing like Supabase Storage. */
class MemoryStore implements PartStore {
  files = new Map<string, Uint8Array>();
  put(path: string, bytes: Uint8Array): Promise<void> {
    this.files.set(path, bytes.slice());
    return Promise.resolve();
  }
  list(folder: string): Promise<Array<{ name: string; size: number | null }>> {
    const out = new Map<string, number | null>();
    for (const [path, bytes] of this.files) {
      if (!path.startsWith(`${folder}/`)) continue;
      const rest = path.slice(folder.length + 1);
      const [head, ...tail] = rest.split("/");
      out.set(head, tail.length ? null : bytes.length);
    }
    return Promise.resolve([...out].map(([name, size]) => ({ name, size })));
  }
  get(path: string): Promise<Uint8Array> {
    const bytes = this.files.get(path);
    if (!bytes) throw new Error(`missing ${path}`);
    return Promise.resolve(bytes);
  }
  remove(paths: string[]): Promise<void> {
    for (const p of paths) this.files.delete(p);
    return Promise.resolve();
  }
}

function ticketFor(size: number, partSize = 4, uid = "user-1") {
  return newTicket(
    { uid, course_id: 7, source_type: "audio", media: "audio/mp4", extension: "m4a", size },
    NOW,
    partSize,
  );
}

const bytes = (n: number, start = 0) => Uint8Array.from({ length: n }, (_, i) => (start + i) % 256);

Deno.test("a signed ticket reads back only for its owner", async () => {
  const ticket = ticketFor(10);
  const token = await signTicket(ticket, KEY);
  assertEquals(await readTicket(token, KEY, "user-1", NOW), ticket);
  await assertRejects(() => readTicket(token, KEY, "someone-else", NOW), UploadError, "not found");
});

Deno.test("a tampered or foreign ticket is refused", async () => {
  const token = await signTicket(ticketFor(10), KEY);
  const [body, sig] = token.split(".");
  const forged = JSON.parse(atob(body.replaceAll("-", "+").replaceAll("_", "/")));
  forged.size = 99;
  const forgedBody = btoa(JSON.stringify(forged)).replaceAll("+", "-").replaceAll("/", "_").replace(/=+$/, "");
  await assertRejects(() => readTicket(`${forgedBody}.${sig}`, KEY, "user-1", NOW), UploadError);
  await assertRejects(() => readTicket(token, "other-key", "user-1", NOW), UploadError);
  await assertRejects(() => readTicket("garbage", KEY, "user-1", NOW), UploadError);
});

Deno.test("an expired ticket says to start again", async () => {
  const ticket = ticketFor(10);
  const token = await signTicket(ticket, KEY);
  const err = await assertRejects(() => readTicket(token, KEY, "user-1", ticket.exp), UploadError);
  assertEquals((err as UploadError).status, 410);
});

Deno.test("parts split the file and the last one is shorter", () => {
  const ticket = ticketFor(10);
  assertEquals(partsTotal(10, 4), 3);
  assertEquals([0, 1, 2].map((i) => partLength(ticket, i)), [4, 4, 2]);
  assertEquals((() => {
    try {
      partLength(ticket, 3);
      return 0;
    } catch (e) {
      return (e as UploadError).status;
    }
  })(), 422);
});

Deno.test("a part of the wrong length is refused", async () => {
  const store = new MemoryStore();
  const ticket = ticketFor(10);
  const err = await assertRejects(() => putPart(store, ticket, 0, bytes(3)), UploadError);
  assertEquals((err as UploadError).status, 422);
  assertEquals(store.files.size, 0);
});

Deno.test("state lists the missing parts so the app resumes after a drop", async () => {
  const store = new MemoryStore();
  const ticket = ticketFor(10);
  await putPart(store, ticket, 0, bytes(4));
  await putPart(store, ticket, 2, bytes(2, 8));
  const state = await uploadState(store, ticket);
  assertEquals(state.received_bytes, 6);
  assertEquals(state.missing_parts, [1]);
  assertEquals(state.parts_total, 3);
});

Deno.test("joining waits for every part, then returns the file in order", async () => {
  const store = new MemoryStore();
  const ticket = ticketFor(10);
  await putPart(store, ticket, 2, bytes(2, 8));
  await putPart(store, ticket, 0, bytes(4));
  const err = await assertRejects(() => joinParts(store, ticket), UploadError);
  assertEquals((err as UploadError).status, 409);
  await putPart(store, ticket, 1, bytes(4, 4));
  await putPart(store, ticket, 1, bytes(4, 4)); // sent twice after a retry: still fine
  assertEquals(await joinParts(store, ticket), bytes(10));
});

Deno.test("cancel removes the parts", async () => {
  const store = new MemoryStore();
  const ticket = ticketFor(10);
  await putPart(store, ticket, 0, bytes(4));
  await removeUpload(store, ticket);
  assertEquals((await uploadState(store, ticket)).received_bytes, 0);
  assertEquals(store.files.size, 0);
});

Deno.test("sweep removes only the student's expired uploads", async () => {
  const store = new MemoryStore();
  const old = { ...ticketFor(4), nonce: `${NOW - 1}-old`, exp: NOW - 1 };
  const live = ticketFor(4);
  const other = { ...ticketFor(4, 4, "user-2"), nonce: `${NOW - 1}-old`, exp: NOW - 1 };
  for (const t of [old, live, other]) await putPart(store, t, 0, bytes(4));
  assertEquals(await sweepExpired(store, "user-1", NOW), 1);
  assertEquals([...store.files.keys()].some((p) => p.startsWith(uploadFolder(old))), false);
  assertEquals([...store.files.keys()].some((p) => p.startsWith(uploadFolder(live))), true);
  assertEquals([...store.files.keys()].some((p) => p.startsWith(uploadFolder(other))), true);
});

Deno.test("a file over the part limit is refused up front", () => {
  try {
    ticketFor(5000, 4);
    throw new Error("expected a refusal");
  } catch (e) {
    assertEquals((e as UploadError).status, 413);
  }
});

Deno.test("a repeated complete finds the lecture the first one made", async () => {
  const store = new MemoryStore();
  const ticket = ticketFor(6);
  await putPart(store, ticket, 0, bytes(4));
  await putPart(store, ticket, 1, bytes(2, 4));
  assertEquals(await completedLecture(store, ticket), null);
  await markCompleted(store, ticket, 42);
  assertEquals(await completedLecture(store, ticket), 42);
  // the parts are gone, only the marker is left
  assertEquals([...store.files.keys()].filter((p) => p.includes("/part-")).length, 0);
  assertEquals(store.files.size, 1);
});
