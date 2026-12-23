// Quiz history (audit row 10): finished quizzes kept on the server, and the
// "14 quizzes · 71% correct" summary the Quizzes, Progress and Profile screens show.
// The rules live here, apart from the database calls in index.ts, so they can be
// tested with `deno test`.

export const MAX_TITLE_CHARS = 200;
export const MAX_QUESTIONS = 100;
export const MAX_ELAPSED_S = 86_400;
export const MAX_SOURCE_KEY_CHARS = 120;
export const DEFAULT_LIMIT = 20;
export const MAX_LIMIT = 100;

type Body = Record<string, unknown>;

/** Bad input from the app; index.ts answers it with HTTP 422. */
export class InvalidQuizResult extends Error {}

export type QuizResultRow = {
  course_id: number;
  lecture_id: number | null;
  title: string;
  question_count: number;
  correct_count: number;
  elapsed_s: number | null;
  source_key: string;
};

const FIELDS = ["course_id", "lecture_id", "title", "question_count", "correct_count", "elapsed_s", "source_key"];

function wholeNumber(value: unknown, name: string, min: number, max: number): number {
  if (typeof value !== "number" || !Number.isInteger(value) || value < min || value > max) {
    throw new InvalidQuizResult(`${name} must be a whole number from ${min} to ${max}`);
  }
  return value;
}

/** Checks a `POST /quiz-results` body and returns the row to save. */
export function cleanQuizResult(body: Body): QuizResultRow {
  for (const key of Object.keys(body)) {
    if (!FIELDS.includes(key)) throw new InvalidQuizResult(`Unknown field ${key}`);
  }
  const questionCount = wholeNumber(body.question_count, "question_count", 1, MAX_QUESTIONS);
  const correctCount = wholeNumber(body.correct_count, "correct_count", 0, questionCount);
  const sourceKey = typeof body.source_key === "string" ? body.source_key.trim() : "";
  if (!sourceKey || sourceKey.length > MAX_SOURCE_KEY_CHARS) {
    throw new InvalidQuizResult(`source_key must be 1 to ${MAX_SOURCE_KEY_CHARS} characters`);
  }
  const title = typeof body.title === "string" ? body.title.replace(/\s+/g, " ").trim() : "";
  if (title.length > MAX_TITLE_CHARS) throw new InvalidQuizResult(`title is over ${MAX_TITLE_CHARS} characters`);
  return {
    course_id: wholeNumber(body.course_id, "course_id", 1, Number.MAX_SAFE_INTEGER),
    lecture_id: body.lecture_id == null ? null : wholeNumber(body.lecture_id, "lecture_id", 1, Number.MAX_SAFE_INTEGER),
    title,
    question_count: questionCount,
    correct_count: correctCount,
    elapsed_s: body.elapsed_s == null ? null : wholeNumber(body.elapsed_s, "elapsed_s", 0, MAX_ELAPSED_S),
    source_key: sourceKey,
  };
}

/** `?limit=` for the history list: 1 to MAX_LIMIT, DEFAULT_LIMIT when missing. */
export function historyLimit(raw: string | null): number {
  if (raw === null || raw.trim() === "") return DEFAULT_LIMIT;
  const value = Number(raw);
  if (!Number.isInteger(value) || value < 1) throw new InvalidQuizResult("limit must be a positive whole number");
  return Math.min(value, MAX_LIMIT);
}

/**
 * The summary line and the newest quizzes. Totals come from the database over
 * every quiz, so they stay right when the list is cut at `limit`.
 */
export function historySummary(totals: Body | undefined, items: Body[]): Body {
  const quizCount = Number(totals?.quiz_count ?? 0);
  const questionCount = Number(totals?.question_count ?? 0);
  const correctCount = Number(totals?.correct_count ?? 0);
  return {
    quiz_count: quizCount,
    question_count: questionCount,
    correct_count: correctCount,
    accuracy: questionCount > 0 ? Math.round((correctCount / questionCount) * 1000) / 1000 : null,
    items: items.map((r) => ({
      result_id: r.result_id,
      course_id: r.course_id,
      lecture_id: r.lecture_id ?? null,
      title: r.title ?? "",
      question_count: r.question_count,
      correct_count: r.correct_count,
      elapsed_s: r.elapsed_s ?? null,
      finished_at: r.finished_at,
    })),
  };
}
