import { assertEquals } from "jsr:@std/assert@1";
import {
  answerFeedback, draftFeedback, EXPLANATION_CHARS, hintGivesAway, questionForStudent, questionSource,
} from "./quiz_feedback.ts";

const chunks = [
  { chunk_id: "l6-000", text: "Intro to deadlocks.", start_s: 0, end_s: 30, slide_no: null },
  { chunk_id: "l6-001", text: "A deadlock needs four conditions: mutual exclusion, hold and wait, no preemption, circular wait.", start_s: 1635, end_s: 1660, slide_no: null },
];

Deno.test("draftFeedback maps the excerpt index to its chunk_id and keeps hint and explanation", () => {
  const out = draftFeedback({
    i: 1, choices: ["Two", "Four", "Three", "One"], answer_index: 1,
    hint: "  Count the conditions   the professor lists. ", explanation: "The lecture lists four conditions.",
  }, chunks);
  assertEquals(out, { hint: "Count the conditions the professor lists.", explanation: "The lecture lists four conditions.", chunk_id: "l6-001" });
});

Deno.test("draftFeedback gives no source for an index outside the excerpts", () => {
  for (const i of [-1, 2, 1.5, "x", undefined]) {
    assertEquals(draftFeedback({ i, choices: ["a", "b"], answer_index: 0 }, chunks).chunk_id, null);
  }
});

Deno.test("draftFeedback drops a hint that quotes the right choice", () => {
  const out = draftFeedback({ i: 0, choices: ["Mutual exclusion", "Paging"], answer_index: 0, hint: "Think of mutual exclusion." }, chunks);
  assertEquals(out.hint, null);
});

Deno.test("draftFeedback trims long explanations and blank fields to null", () => {
  const out = draftFeedback({ i: 0, choices: ["a", "b"], answer_index: 0, hint: "   ", explanation: "x".repeat(2000) }, chunks);
  assertEquals(out.hint, null);
  assertEquals(out.explanation!.length, EXPLANATION_CHARS);
});

Deno.test("hintGivesAway ignores very short answers like a single letter", () => {
  assertEquals(hintGivesAway("Think about a", ["a", "b"], 0), false);
  assertEquals(hintGivesAway("It is FOUR", ["two", "four"], 1), true);
});

Deno.test("questionSource gives lecture, time and a short quote for a recording", () => {
  const source = questionSource(chunks[1], { lecture_id: 6, title: "Lecture 6", source_type: "audio" });
  assertEquals(source?.lecture_id, 6);
  assertEquals(source?.lecture_title, "Lecture 6");
  assertEquals(source?.start_s, 1635);
  assertEquals(source?.has_audio, true);
  assertEquals(source?.slide_no, null);
});

Deno.test("questionSource gives the slide number for slides and cuts long text", () => {
  const source = questionSource(
    { chunk_id: "s-3", text: "word ".repeat(100), start_s: null, end_s: null, slide_no: 12 },
    { lecture_id: 7, title: "Slides 7", source_type: "slides" },
  );
  assertEquals(source?.slide_no, 12);
  assertEquals(source?.has_audio, false);
  assertEquals((source?.text as string).length, 160);
});

Deno.test("answerFeedback sends the key, explanation and source; null source without a chunk", () => {
  const q = { answer_index: 2, explanation: "Because the slide says so." };
  assertEquals(answerFeedback(q, null, null), { correct_index: 2, explanation: "Because the slide says so.", source: null });
  assertEquals(answerFeedback({ answer_index: 0 }, chunks[0], { lecture_id: 1, title: "L1", source_type: "audio" }).explanation, null);
});

Deno.test("questionForStudent sends the hint but never the key, explanation or excerpt", () => {
  const out = questionForStudent({
    question_id: 3, course_id: 1, lecture_id: 6, topic_id: 2, stem: "?", choices: ["a", "b"], answer_index: 1,
    answer_agreement: 1, hint: "Look again.", explanation: "b because.", chunk_id: "l6-001",
  });
  assertEquals(out, { question_id: 3, topic_id: 2, stem: "?", choices: ["a", "b"], answer_agreement: 1, hint: "Look again.", has_source: true });
  assertEquals(questionForStudent({ question_id: 4, topic_id: 2, stem: "?", choices: [] }).has_source, false);
});
