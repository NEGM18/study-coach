// The topic detail screen (audit row 14): how a student's mastery of one topic changed, how many
// questions they answered on it, and a few quotes from the lectures that teach it (Model C tags
// each lecture chunk with a topic). Pure helpers; index.ts reads the rows.

type Json = Record<string, unknown>;

export const HISTORY_POINTS = 30;
export const MAX_QUOTES = 3;
export const QUOTE_CHARS = 280;

export interface MasteryPoint {
  mastery: number;
  recorded_at: string;
}

export interface QuoteChunk {
  chunk_id: string;
  lecture_id: number;
  text: string;
  topic_confidence: number | null;
  start_s: number | null;
  slide_no: number | null;
}

/** The last HISTORY_POINTS values, oldest first. */
export function trimHistory(points: MasteryPoint[]): MasteryPoint[] {
  const sorted = [...points].sort((a, b) => a.recorded_at.localeCompare(b.recorded_at));
  return sorted.slice(-HISTORY_POINTS).map((p) => ({ mastery: Number(p.mastery), recorded_at: p.recorded_at }));
}

/** First and latest value of the whole history, for "20 % → 38 %". Null with no history. */
export function historyChange(points: MasteryPoint[]): { from: number; to: number } | null {
  if (!points.length) return null;
  const sorted = [...points].sort((a, b) => a.recorded_at.localeCompare(b.recorded_at));
  return { from: Number(sorted[0].mastery), to: Number(sorted[sorted.length - 1].mastery) };
}

/** Shortens a quote at a word break, with an ellipsis when cut. */
export function shortQuote(text: string, max = QUOTE_CHARS): string {
  const clean = text.replace(/\s+/g, " ").trim();
  if (clean.length <= max) return clean;
  const cut = clean.slice(0, max);
  const space = cut.lastIndexOf(" ");
  return `${(space > max * 0.6 ? cut.slice(0, space) : cut).trimEnd()}…`;
}

/**
 * Up to MAX_QUOTES chunks to quote: the most confidently tagged first, one per lecture before a
 * second from the same lecture, and never a chunk too short to say anything.
 */
export function pickQuotes(chunks: QuoteChunk[], max = MAX_QUOTES): QuoteChunk[] {
  const usable = chunks
    .filter((c) => c.text.replace(/\s+/g, " ").trim().length >= 20)
    .sort((a, b) =>
      (b.topic_confidence ?? 0) - (a.topic_confidence ?? 0) || a.lecture_id - b.lecture_id ||
      a.chunk_id.localeCompare(b.chunk_id)
    );
  const picked: QuoteChunk[] = [];
  const lectures = new Set<number>();
  for (const chunk of usable) {
    if (picked.length >= max) break;
    if (lectures.has(chunk.lecture_id)) continue;
    picked.push(chunk);
    lectures.add(chunk.lecture_id);
  }
  for (const chunk of usable) {
    if (picked.length >= max) break;
    if (!picked.includes(chunk)) picked.push(chunk);
  }
  return picked;
}

/** A quote row for the app, with the lecture's title. */
export function quoteRow(chunk: QuoteChunk, lectureTitle: string): Json {
  return {
    chunk_id: chunk.chunk_id,
    lecture_id: chunk.lecture_id,
    lecture_title: lectureTitle,
    text: shortQuote(chunk.text),
    start_s: chunk.start_s,
    slide_no: chunk.slide_no,
  };
}
