import { assert, assertEquals, assertRejects } from "jsr:@std/assert@1";
import { cosine, embedTexts, MIN_EXCERPTS, pickByMeaning, pickByWords, searchText } from "./retrieval.ts";

const chunk = (id: string, text: string) => ({ chunk_id: id, text });

Deno.test("cosine similarity", () => {
  assertEquals(cosine([1, 0], [1, 0]), 1);
  assertEquals(cosine([1, 0], [0, 1]), 0);
  assertEquals(cosine([1, 0], [1, 0, 0]), 0);
  assertEquals(cosine([0, 0], [1, 0]), 0);
});

Deno.test("matches by meaning, not shared words: an Arabic excerpt answers an English question", () => {
  // The Arabic excerpt shares no word with the question but its vector is closest.
  const chunks = [chunk("a", "الـ deadlock بيحصل لما كل process مستنية التانية"), chunk("b", "question about scheduling words words")];
  const vectors = new Map([["a", [0.9, 0.1]], ["b", [0.1, 0.9]]]);
  const picked = pickByMeaning(chunks, vectors, [1, 0], { count: 1 });
  assertEquals(picked?.map((c) => c.chunk_id), ["a"]);
  // Word overlap would have picked the other one.
  assertEquals(pickByWords(chunks, "question about deadlock words", 130).map((c) => c.chunk_id), ["b"]);
});

Deno.test("sends only the relevant excerpts, in course order, within the budget", () => {
  const chunks = Array.from({ length: 30 }, (_, i) => chunk(`c${String(i).padStart(2, "0")}`, "x".repeat(40)));
  // c05..c09 point at the question; the rest point away.
  const vectors = new Map(chunks.map((c, i) => [c.chunk_id, i >= 5 && i < 10 ? [1, 0.05 * i] : [0, 1]]));
  const picked = pickByMeaning(chunks, vectors, [1, 0])!;
  assertEquals(picked.length, MIN_EXCERPTS); // 5 close ones, then one more to reach the minimum
  for (const id of ["c05", "c06", "c07", "c08", "c09"]) assert(picked.some((c) => c.chunk_id === id), id);
  const ids = picked.map((c) => c.chunk_id);
  assertEquals(ids, [...ids].sort());
  const small = pickByMeaning(chunks, vectors, [1, 0], { chars: 250 })!;
  assert(small.reduce((n, c) => n + c.text.length + 60, 0) <= 250);
});

Deno.test("no vector for an excerpt means fall back", () => {
  assertEquals(pickByMeaning([chunk("a", "t")], new Map(), [1]), null);
  assertEquals(pickByMeaning([chunk("a", "t")], new Map([["a", [1]]]), []), null);
});

Deno.test("word overlap fallback sends a small course whole", () => {
  const chunks = [chunk("a", "one"), chunk("b", "two")];
  assertEquals(pickByWords(chunks, "nothing", 10_000), chunks);
});

Deno.test("follow-ups search with the previous question too", () => {
  assertEquals(searchText("explain more", [{ is_user: true, text: "what is a deadlock" }, { is_user: false, text: "A deadlock is" }]),
    "what is a deadlock\nexplain more");
  assertEquals(searchText("hi", []), "hi");
});

function fakeFetch(dims: number, calls: unknown[]): typeof fetch {
  return ((_url: string, init: RequestInit) => {
    const body = JSON.parse(String(init.body));
    calls.push(body);
    const embeddings = body.requests.map((_: unknown, i: number) => ({ values: Array.from({ length: dims }, (_, d) => i + d) }));
    return Promise.resolve(new Response(JSON.stringify({ embeddings })));
  }) as unknown as typeof fetch;
}

Deno.test("embeds in batches of 100 with the task type and size asked for", async () => {
  const calls: { requests: { taskType: string; outputDimensionality: number }[] }[] = [];
  const texts = Array.from({ length: 250 }, (_, i) => `t${i}`);
  const out = await embedTexts(texts, "RETRIEVAL_DOCUMENT", { key: "k", model: "m", dims: 4, fetchFn: fakeFetch(4, calls) });
  assertEquals(out.length, 250);
  assertEquals(calls.map((c) => c.requests.length), [100, 100, 50]);
  assertEquals(calls[0].requests[0].taskType, "RETRIEVAL_DOCUMENT");
  assertEquals(calls[0].requests[0].outputDimensionality, 4);
});

Deno.test("a wrong-sized answer or a missing key is an error, so the tutor falls back", async () => {
  await assertRejects(() => embedTexts(["a"], "RETRIEVAL_QUERY", { key: "k", model: "m", dims: 8, fetchFn: fakeFetch(4, []) }));
  await assertRejects(() => embedTexts(["a"], "RETRIEVAL_QUERY", { key: "", model: "m", dims: 4 }));
  const failing = (() => Promise.resolve(new Response("no", { status: 429 }))) as unknown as typeof fetch;
  await assertRejects(() => embedTexts(["a"], "RETRIEVAL_QUERY", { key: "k", model: "m", dims: 4, fetchFn: failing }));
});
