// How the tutor picks which lecture excerpts to read (presentation prompt table,
// Lecture 2 and 4: "find the slides by meaning, send only the relevant ones").
//
// Excerpts and the question are turned into Gemini embeddings; the excerpts
// closest in meaning (cosine similarity) are sent, up to a small budget. Word
// overlap stays only as the fallback when embeddings can't be had (no key, the
// embeddings table not migrated yet, or the API failing).
//
// No Supabase imports here: index.ts passes in fetch and stores vectors, so
// retrieval_test.ts runs with fakes.

export type Excerpt = { chunk_id: string; text: string };

export const MEANING_EXCERPTS = 24;
export const MEANING_CHARS = 40_000;
/** Excerpts scoring this far below the best one are not sent, unless needed to reach MIN_EXCERPTS. */
export const MEANING_DROP = 0.2;
export const MIN_EXCERPTS = 6;
export const EMBED_BATCH = 100;
export const EMBED_TEXT_CHARS = 2_000;

export function size(c: Excerpt): number {
  return c.text.length + 60;
}

export function cosine(a: number[], b: number[]): number {
  if (!a.length || a.length !== b.length) return 0;
  let dot = 0;
  let na = 0;
  let nb = 0;
  for (let i = 0; i < a.length; i++) {
    dot += a[i] * b[i];
    na += a[i] * a[i];
    nb += b[i] * b[i];
  }
  return na && nb ? dot / Math.sqrt(na * nb) : 0;
}

/**
 * The excerpts closest in meaning to the question, kept in their given order.
 * Returns null when some excerpt has no vector, so the caller falls back.
 */
export function pickByMeaning<T extends Excerpt>(
  chunks: T[],
  vectors: Map<string, number[]>,
  query: number[],
  limits: { count?: number; chars?: number } = {},
): T[] | null {
  if (!query.length || chunks.some((c) => !vectors.has(c.chunk_id))) return null;
  const count = limits.count ?? MEANING_EXCERPTS;
  const chars = limits.chars ?? MEANING_CHARS;
  const ranked = chunks.map((c, i) => ({ c, i, s: cosine(vectors.get(c.chunk_id)!, query) }))
    .sort((a, b) => b.s - a.s || a.i - b.i);
  const top = ranked[0]?.s ?? 0;
  const kept = new Set<number>();
  let used = 0;
  for (const r of ranked) {
    if (kept.size >= count) break;
    if (r.s < top - MEANING_DROP && kept.size >= MIN_EXCERPTS) break;
    if (used + size(r.c) > chars) continue;
    kept.add(r.i);
    used += size(r.c);
  }
  return chunks.filter((_, i) => kept.has(i));
}

/** Words of 3+ letters, Arabic or Latin, lower-cased. */
export function words(text: string): string[] {
  return text.toLowerCase().match(/[\p{L}\p{N}]{3,}/gu) ?? [];
}

/**
 * Fallback only. A course that fits the budget is sent whole; a bigger one keeps
 * the excerpts sharing the most words with the question, in their given order.
 */
export function pickByWords<T extends Excerpt>(chunks: T[], question: string, chars: number): T[] {
  if (chunks.reduce((n, c) => n + size(c), 0) <= chars) return chunks;
  const asked = new Set(words(question));
  const score = (c: T) => words(c.text).filter((w) => asked.has(w)).length;
  const ranked = chunks.map((c, i) => ({ c, i, s: score(c) })).sort((a, b) => b.s - a.s || a.i - b.i);
  const kept = new Set<number>();
  let used = 0;
  for (const r of ranked) {
    if (used + size(r.c) > chars) continue;
    kept.add(r.i);
    used += size(r.c);
  }
  return chunks.filter((_, i) => kept.has(i));
}

export type EmbedTask = "RETRIEVAL_DOCUMENT" | "RETRIEVAL_QUERY";
export type EmbedOptions = {
  key: string;
  model: string;
  dims: number;
  fetchFn?: typeof fetch;
  timeoutMs?: number;
  /** Called once per API response, for cost tracking. */
  onResponse?: (body: Record<string, unknown>) => Promise<void> | void;
};

/** Gemini embeddings for `texts`, in order, sent in batches of EMBED_BATCH. */
export async function embedTexts(texts: string[], task: EmbedTask, opts: EmbedOptions): Promise<number[][]> {
  if (!opts.key) throw new Error("GEMINI_API_KEY is not set");
  const fetchFn = opts.fetchFn ?? fetch;
  const batches: string[][] = [];
  for (let i = 0; i < texts.length; i += EMBED_BATCH) batches.push(texts.slice(i, i + EMBED_BATCH));
  const results = await Promise.all(batches.map(async (batch) => {
    const response = await fetchFn(
      `https://generativelanguage.googleapis.com/v1beta/models/${opts.model}:batchEmbedContents`,
      {
        method: "POST",
        headers: { "Content-Type": "application/json", "x-goog-api-key": opts.key },
        signal: AbortSignal.timeout(opts.timeoutMs ?? 20_000),
        body: JSON.stringify({
          requests: batch.map((text) => ({
            model: `models/${opts.model}`,
            content: { parts: [{ text: text.replace(/\s+/g, " ").slice(0, EMBED_TEXT_CHARS) || " " }] },
            taskType: task,
            outputDimensionality: opts.dims,
          })),
        }),
      },
    );
    if (!response.ok) throw new Error(`embeddings ${response.status}: ${(await response.text()).slice(0, 200)}`);
    const body = await response.json() as Record<string, unknown>;
    await opts.onResponse?.(body);
    const vectors = ((body.embeddings as { values?: unknown }[]) ?? []).map((e) =>
      Array.isArray(e?.values) ? (e.values as unknown[]).map(Number) : []
    );
    if (vectors.length !== batch.length || vectors.some((v) => v.length !== opts.dims || v.some((x) => !Number.isFinite(x)))) {
      throw new Error("embeddings: wrong number or size of vectors");
    }
    return vectors;
  }));
  return results.flat();
}

/** The text the tutor searches with: the question, plus the student's previous question for follow-ups. */
export function searchText(message: string, history: { is_user?: unknown; text?: unknown }[]): string {
  const previous = [...history].reverse().find((h) => h.is_user && String(h.text ?? "").trim());
  return previous ? `${String(previous.text).slice(0, 500)}\n${message}` : message;
}
