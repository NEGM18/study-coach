import { assertEquals, assertThrows } from "jsr:@std/assert@1";
import { cleanQuizResult, historyLimit, historySummary, InvalidQuizResult, MAX_LIMIT } from "./quiz_history.ts";

const body = { course_id: 2, lecture_id: 6, title: "  Lecture 6:  Deadlocks ", question_count: 5, correct_count: 4, elapsed_s: 310, source_key: "lecture-6-1766500000000" };

Deno.test("cleanQuizResult keeps a finished quiz and tidies the title", () => {
  assertEquals(cleanQuizResult(body), { ...body, title: "Lecture 6: Deadlocks" });
});

Deno.test("cleanQuizResult allows a course quiz with no lecture and no time", () => {
  const row = cleanQuizResult({ course_id: 2, question_count: 10, correct_count: 0, source_key: "course-2-1" });
  assertEquals(row.lecture_id, null);
  assertEquals(row.elapsed_s, null);
  assertEquals(row.title, "");
});

Deno.test("cleanQuizResult refuses bad counts, keys and unknown fields", () => {
  const bad: Record<string, unknown>[] = [
    { ...body, correct_count: 6 },
    { ...body, question_count: 0 },
    { ...body, question_count: 2.5 },
    { ...body, correct_count: -1 },
    { ...body, source_key: " " },
    { ...body, source_key: "k".repeat(121) },
    { ...body, course_id: "2" },
    { ...body, user_id: "someone-else" },
    { ...body, title: "t".repeat(201) },
  ];
  for (const b of bad) assertThrows(() => cleanQuizResult(b), InvalidQuizResult);
});

Deno.test("historyLimit defaults, caps and refuses nonsense", () => {
  assertEquals(historyLimit(null), 20);
  assertEquals(historyLimit("5"), 5);
  assertEquals(historyLimit("5000"), MAX_LIMIT);
  assertThrows(() => historyLimit("0"), InvalidQuizResult);
  assertThrows(() => historyLimit("x"), InvalidQuizResult);
});

Deno.test("historySummary gives the summary line from the totals, not the cut list", () => {
  const out = historySummary({ quiz_count: 14, question_count: 100, correct_count: 71 }, [
    { result_id: 9, course_id: 2, lecture_id: 6, title: "Lecture 6", question_count: 5, correct_count: 4, elapsed_s: 300, finished_at: "2026-12-23T10:00:00Z" },
  ]);
  assertEquals(out.quiz_count, 14);
  assertEquals(out.accuracy, 0.71);
  assertEquals((out.items as unknown[]).length, 1);
});

Deno.test("historySummary has no accuracy before the first quiz", () => {
  const out = historySummary(undefined, []);
  assertEquals(out, { quiz_count: 0, question_count: 0, correct_count: 0, accuracy: null, items: [] });
});
