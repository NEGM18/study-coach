// Resumable lecture uploads (audit row 7).
//
// The app sends a lecture in parts so a dropped connection on mobile data resumes from the
// last part instead of starting over, and the progress bar shows bytes really sent.
//
//   POST   /lectures/uploads?course_id&title&source_type&size   (Content-Type = the file's type)
//          -> { upload_id, part_size, parts_total, size }
//   GET    /lectures/uploads/{upload_id}            -> what the server has: received_bytes, missing_parts
//   PUT    /lectures/uploads/{upload_id}/parts/{n}  -> stores part n (safe to repeat)
//   POST   /lectures/uploads/{upload_id}/complete?title  -> joins the parts and queues the lecture,
//          same answer as POST /lectures
//   DELETE /lectures/uploads/{upload_id}            -> the student cancelled: removes the parts
//
// No migration: upload_id is a signed ticket (HMAC with the service key) that carries the course,
// type, size and owner, and the parts sit in the lecture bucket under uploads/<user>/<nonce>/,
// stored with the lecture's own content type. The nonce starts with the ticket's expiry, so a
// new upload can sweep the same student's expired leftovers. POST /lectures stays as it was.

export const PART_SIZE = 2 * 1024 * 1024;
export const TICKET_SECONDS = 24 * 60 * 60;
const MAX_PARTS = 1000;

export type UploadTicket = {
  v: 1;
  uid: string;
  course_id: number;
  source_type: string;
  media: string;
  extension: string;
  size: number;
  part_size: number;
  nonce: string;
  exp: number;
};

/** The storage calls this module needs; index.ts adapts the Supabase bucket to it. */
export interface PartStore {
  put(path: string, bytes: Uint8Array, media: string): Promise<void>;
  /** Files directly under `folder`, with their sizes in bytes. Sub-folders have size null. */
  list(folder: string): Promise<Array<{ name: string; size: number | null }>>;
  get(path: string): Promise<Uint8Array>;
  remove(paths: string[]): Promise<void>;
}

export class UploadError extends Error {
  constructor(public status: number, message: string) {
    super(message);
  }
}

const encoder = new TextEncoder();

function base64url(bytes: Uint8Array): string {
  let binary = "";
  for (const b of bytes) binary += String.fromCharCode(b);
  return btoa(binary).replaceAll("+", "-").replaceAll("/", "_").replace(/=+$/, "");
}

function fromBase64url(text: string): Uint8Array {
  const padded = text.replaceAll("-", "+").replaceAll("_", "/") + "=".repeat((4 - (text.length % 4)) % 4);
  const binary = atob(padded);
  return Uint8Array.from(binary, (c) => c.charCodeAt(0));
}

async function hmac(key: string, body: string): Promise<string> {
  const cryptoKey = await crypto.subtle.importKey(
    "raw",
    encoder.encode(key),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  return base64url(new Uint8Array(await crypto.subtle.sign("HMAC", cryptoKey, encoder.encode(body))));
}

function sameText(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}

/** How many parts a file of `size` bytes takes. */
export function partsTotal(size: number, partSize: number): number {
  return Math.ceil(size / partSize);
}

/** A new ticket for `size` bytes. `nowS` is the current Unix time in seconds. */
export function newTicket(
  fields: Pick<UploadTicket, "uid" | "course_id" | "source_type" | "media" | "extension" | "size">,
  nowS: number,
  partSize = PART_SIZE,
): UploadTicket {
  if (!Number.isInteger(fields.size) || fields.size <= 0) throw new UploadError(422, "Invalid size");
  if (partsTotal(fields.size, partSize) > MAX_PARTS) throw new UploadError(413, "Lecture exceeds the upload limit");
  const exp = nowS + TICKET_SECONDS;
  const nonce = `${exp}-${crypto.randomUUID().replaceAll("-", "")}`;
  return { v: 1, ...fields, part_size: partSize, nonce, exp };
}

export async function signTicket(ticket: UploadTicket, key: string): Promise<string> {
  const body = base64url(encoder.encode(JSON.stringify(ticket)));
  return `${body}.${await hmac(key, body)}`;
}

/** The ticket in `token` if its signature holds, it hasn't expired and it belongs to `uid`; else 404. */
export async function readTicket(token: string, key: string, uid: string, nowS: number): Promise<UploadTicket> {
  const [body, signature, extra] = token.split(".");
  if (!body || !signature || extra !== undefined) throw new UploadError(404, "Upload not found");
  if (!sameText(signature, await hmac(key, body))) throw new UploadError(404, "Upload not found");
  let ticket: UploadTicket;
  try {
    ticket = JSON.parse(new TextDecoder().decode(fromBase64url(body))) as UploadTicket;
  } catch {
    throw new UploadError(404, "Upload not found");
  }
  if (ticket.v !== 1 || ticket.uid !== uid) throw new UploadError(404, "Upload not found");
  if (ticket.exp <= nowS) throw new UploadError(410, "Upload expired; start it again");
  return ticket;
}

export function uploadFolder(ticket: UploadTicket): string {
  return `uploads/${ticket.uid}/${ticket.nonce}`;
}

export function partName(ticket: UploadTicket, index: number): string {
  return `part-${String(index).padStart(4, "0")}.${ticket.extension}`;
}

/** The exact length part `index` must have. Throws 422 for an index outside the file. */
export function partLength(ticket: UploadTicket, index: number): number {
  const total = partsTotal(ticket.size, ticket.part_size);
  if (!Number.isInteger(index) || index < 0 || index >= total) throw new UploadError(422, "Invalid part number");
  return index === total - 1 ? ticket.size - ticket.part_size * (total - 1) : ticket.part_size;
}

/** Stores one part after checking its length. Storing a part again replaces it. */
export async function putPart(store: PartStore, ticket: UploadTicket, index: number, bytes: Uint8Array): Promise<void> {
  const expected = partLength(ticket, index);
  if (bytes.length !== expected) {
    throw new UploadError(422, `Part ${index} must be ${expected} bytes, got ${bytes.length}`);
  }
  await store.put(`${uploadFolder(ticket)}/${partName(ticket, index)}`, bytes, ticket.media);
}

/** What the server holds for this upload, for the app to resume from. */
export async function uploadState(store: PartStore, ticket: UploadTicket): Promise<Record<string, unknown>> {
  const total = partsTotal(ticket.size, ticket.part_size);
  const sizes = new Map((await store.list(uploadFolder(ticket))).map((f) => [f.name, f.size]));
  const missing: number[] = [];
  let received = 0;
  for (let i = 0; i < total; i++) {
    const length = partLength(ticket, i);
    if (sizes.get(partName(ticket, i)) === length) received += length;
    else missing.push(i);
  }
  return {
    size: ticket.size,
    part_size: ticket.part_size,
    parts_total: total,
    received_bytes: received,
    missing_parts: missing,
    expires_at: new Date(ticket.exp * 1000).toISOString(),
  };
}

/** The whole file, in order. Throws 409 with the missing part numbers when it isn't all there yet. */
export async function joinParts(store: PartStore, ticket: UploadTicket): Promise<Uint8Array<ArrayBuffer>> {
  const state = await uploadState(store, ticket);
  const missing = state.missing_parts as number[];
  if (missing.length) throw new UploadError(409, `Parts still missing: ${missing.slice(0, 20).join(",")}`);
  const whole = new Uint8Array(ticket.size);
  const total = state.parts_total as number;
  for (let i = 0; i < total; i++) {
    const bytes = await store.get(`${uploadFolder(ticket)}/${partName(ticket, i)}`);
    if (bytes.length !== partLength(ticket, i)) throw new UploadError(409, `Part ${i} changed; send it again`);
    whole.set(bytes, i * ticket.part_size);
  }
  return whole;
}

/** Removes every part of this upload. */
export async function removeUpload(store: PartStore, ticket: UploadTicket): Promise<void> {
  const folder = uploadFolder(ticket);
  const files = await store.list(folder);
  if (files.length) await store.remove(files.map((f) => `${folder}/${f.name}`));
}

/** Removes this student's uploads whose tickets have expired (their nonce starts with the expiry). */
export async function sweepExpired(store: PartStore, uid: string, nowS: number, limit = 5): Promise<number> {
  const root = `uploads/${uid}`;
  let swept = 0;
  for (const entry of await store.list(root)) {
    if (swept >= limit) break;
    const exp = Number(entry.name.split("-")[0]);
    if (entry.size !== null || !Number.isFinite(exp) || exp > nowS) continue;
    const folder = `${root}/${entry.name}`;
    const files = await store.list(folder);
    if (files.length) await store.remove(files.map((f) => `${folder}/${f.name}`));
    swept++;
  }
  return swept;
}

/**
 * After the lecture is queued: drops the parts and leaves a one-byte marker naming the lecture, so a
 * `complete` call repeated after a dropped answer returns the same lecture instead of failing.
 */
export async function markCompleted(store: PartStore, ticket: UploadTicket, lectureId: number): Promise<void> {
  const folder = uploadFolder(ticket);
  await store.put(`${folder}/done-${lectureId}.${ticket.extension}`, new Uint8Array([1]), ticket.media);
  const parts = (await store.list(folder)).filter((f) => f.name.startsWith("part-"));
  if (parts.length) await store.remove(parts.map((f) => `${folder}/${f.name}`));
}

/** The lecture an earlier `complete` of this upload made, or null. */
export async function completedLecture(store: PartStore, ticket: UploadTicket): Promise<number | null> {
  for (const file of await store.list(uploadFolder(ticket))) {
    const m = file.name.match(/^done-(\d+)\./);
    if (m) return Number(m[1]);
  }
  return null;
}
