// Per-question hint, explanation and source (audit row 8, App Preview screen 4:
// "every answer explains why and points to the exact slide").
//
// Generation: the model writes a hint, an explanation and the index of the excerpt
// each question comes from; draftFeedback() checks them and turns the index into
// the excerpt's chunk_id. Grading: answerFeedback() builds what the app shows after
// an answer, from the stored question and its excerpt, so the source time or slide
// is always the real one. The explanation and the right choice are sent only after
// the student answers, never with the question.
//
// Pure logic only, so it can be tested without a database.

type Json = Record<string, unknown>;

export const HINT_CHARS = 300;
export const EXPLANATION_CHARS = 1000;
export const SOURCE_QUOTE_CHARS = 160;

/** Prompt lines that ask for the three extra fields of each question. */
export const FEEDBACK_RULES = [
  "For each question also give:",
  "- i: the index of the excerpt the question comes from;",
  "- hint: one short sentence that points the student to the idea without giving the answer away (no choice text, no letter);",
  "- explanation: 1 to 3 sentences on why the correct choice is right and, if useful, why the most tempting wrong choice is wrong,",
  "  using only what the excerpt says, in the excerpt's language.",
].join("\n");

/** Extra properties for each question item of a JSON response schema. */
export const FEEDBACK_SCHEMA_PROPERTIES = {
  i: { type: "integer" },
  hint: { type: "string" },
  explanation: { type: "string" },
};

export type DraftFeedback = { hint: string | null; explanation: string | null; chunk_id: string | null };

function cleanText(value: unknown, maxChars: number): string | null {
  if (typeof value !== "string") return null;
  const text = value.replace(/\s+/g, " ").trim();
  if (!text) return null;
  return text.length > maxChars ? `${text.slice(0, maxChars - 1)}…` : text;
}

/** True when the hint names a choice outright, which would give the answer away. */
export function hintGivesAway(hint: string, choices: string[], answerIndex: number): boolean {
  const normal = (t: string) => t.replace(/\s+/g, " ").trim().toLowerCase();
  const answer = normal(choices[answerIndex] ?? "");
  return answer.length >= 3 && normal(hint).includes(answer);
}

/**
 * Hint, explanation and source excerpt of one drafted question. An index outside
 * the excerpt list gives no source; a hint that quotes the right choice is dropped.
 */
export function draftFeedback(question: Json, chunks: Json[]): DraftFeedback {
  const i = Number(question.i);
  const chunk = Number.isInteger(i) && i >= 0 && i < chunks.length ? chunks[i] : undefined;
  const choices = Array.isArray(question.choices) ? (question.choices as unknown[]).map(String) : [];
  let hint = cleanText(question.hint, HINT_CHARS);
  if (hint && hintGivesAway(hint, choices, Number(question.answer_index))) hint = null;
  return {
    hint,
    explanation: cleanText(question.explanation, EXPLANATION_CHARS),
    chunk_id: chunk ? String(chunk.chunk_id) : null,
  };
}

/** The excerpt a question links to, as the app shows it: lecture, time or slide, and a short quote. */
export function questionSource(chunk: Json | null | undefined, lecture: Json | null | undefined): Json | null {
  if (!chunk || !lecture) return null;
  const text = String(chunk.text ?? "").replace(/\s+/g, " ").trim();
  const duration = typeof lecture.duration_s === "number" ? lecture.duration_s : null;
  const time = (value: unknown): number | null => {
    if (typeof value !== "number" || !Number.isFinite(value) || value < 0) return null;
    return duration != null && value > duration ? duration : value;
  };
  const startS = time(chunk.start_s);
  return {
    chunk_id: String(chunk.chunk_id),
    lecture_id: Number(lecture.lecture_id),
    lecture_title: String(lecture.title ?? ""),
    text: text.length > SOURCE_QUOTE_CHARS ? `${text.slice(0, SOURCE_QUOTE_CHARS - 1)}…` : text,
    start_s: startS,
    end_s: time(chunk.end_s),
    slide_no: typeof chunk.slide_no === "number" ? chunk.slide_no : null,
    has_audio: lecture.source_type === "audio" && startS != null,
  };
}

/**
 * A question as the app gets it before answering: the hint, but not the key,
 * the explanation or the source excerpt (the explanation names the answer).
 */
export function questionForStudent(q: Json): Json {
  return {
    question_id: q.question_id, topic_id: q.topic_id, stem: q.stem, choices: q.choices,
    answer_agreement: q.answer_agreement ?? null, hint: q.hint ?? null, has_source: q.chunk_id != null,
  };
}

/** What the app shows after an answer: the right choice, why, and where to read it. */
export function answerFeedback(question: Json, chunk: Json | null | undefined, lecture: Json | null | undefined): Json {
  return {
    correct_index: Number.isInteger(question.answer_index) ? question.answer_index : null,
    explanation: cleanText(question.explanation, EXPLANATION_CHARS),
    source: questionSource(chunk, lecture),
  };
}
