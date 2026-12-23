// deno test supabase/functions/api/topic_detail_test.ts
import { assertEquals } from "jsr:@std/assert@1";
import { historyChange, HISTORY_POINTS, pickQuotes, type QuoteChunk, shortQuote, trimHistory } from "./topic_detail.ts";

const point = (mastery: number, day: number) => ({ mastery, recorded_at: `2026-12-${String(day).padStart(2, "0")}T10:00:00Z` });

Deno.test("history change runs from the first value to the latest", () => {
  assertEquals(historyChange([point(0.38, 20), point(0.2, 10), point(0.31, 15)]), { from: 0.2, to: 0.38 });
  assertEquals(historyChange([]), null);
});

Deno.test("history keeps the latest points, oldest first", () => {
  const points = Array.from({ length: HISTORY_POINTS + 5 }, (_, i) => ({
    mastery: i / 100,
    recorded_at: new Date(Date.UTC(2026, 10, 1) + i * 3_600_000).toISOString(),
  }));
  const kept = trimHistory(points.reverse());
  assertEquals(kept.length, HISTORY_POINTS);
  assertEquals(kept[0].mastery, 0.05);
  assertEquals(kept[kept.length - 1].mastery, 0.34);
});

Deno.test("a long quote is cut at a word with an ellipsis", () => {
  const text = "deadlock ".repeat(60);
  const quote = shortQuote(text, 50);
  assertEquals(quote.endsWith("…"), true);
  assertEquals(quote.length <= 51, true);
  assertEquals(shortQuote("  a short   quote "), "a short quote");
});

Deno.test("quotes favour confident tags and spread over lectures", () => {
  const chunk = (id: string, lecture: number, confidence: number, text = "a deadlock needs four conditions at once") =>
    ({ chunk_id: id, lecture_id: lecture, text, topic_confidence: confidence, start_s: 10, slide_no: null }) as QuoteChunk;
  const picked = pickQuotes([
    chunk("a1", 1, 0.95),
    chunk("a2", 1, 0.9),
    chunk("b1", 2, 0.6),
    chunk("c1", 3, 0.99, "too short"),
    chunk("d1", 4, 0.5),
  ]);
  assertEquals(picked.map((c) => c.chunk_id), ["a1", "b1", "d1"]);
  assertEquals(pickQuotes([chunk("a1", 1, 0.9), chunk("a2", 1, 0.8)]).map((c) => c.chunk_id), ["a1", "a2"]);
});
