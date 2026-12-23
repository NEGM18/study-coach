// "Which explanation is clearer?" (F20; App Preview doc, section 6 item 4 and
// screen 7; course Lecture 5: preference data, reward models, RLHF).
//
// After a student answers a quiz question, the app asks for an explanation of
// the right answer. Sometimes the server sends two explanations written in
// different styles and the student taps the clearer one. Each tap is stored as
// a preference pair (question, better explanation, worse explanation).
//
// The pairs train a small Bradley-Terry reward model over the explanation
// styles, per student, with the whole class's picks as its prior:
//   P(style i beats style j) = sigmoid(score_i - score_j).
// The highest-scoring style is used for the student's later explanations and
// is passed to the coach chat, so the picks change how the app explains things.
//
// This file has no Supabase or Gemini imports: index.ts passes in a store and
// an LLM function, so the tests run with fakes (preferences_test.ts).

import { buildPrompt, TEMPERATURE } from "./prompts/mod.ts";

export type Json = Record<string, unknown>;

export const STYLES = ["step_by_step", "analogy", "example", "definition"] as const;
export type Style = typeof STYLES[number];
export type Lang = "ar" | "en";

/** Explanations are factual: a cold temperature (Lecture 4, one temperature per task). */
export const EXPLANATION_TEMPERATURE = TEMPERATURE.explanation;
/** The first picks are always asked, so the model has something to learn from. */
export const WARMUP_PICKS = 4;
/** After the warm-up, about one answer in three asks. */
export const ASK_RATE = 0.34;
/** L2 pull of a student's scores toward the class's scores. */
export const PRIOR_WEIGHT = 1.0;
const MAX_EXPLANATION_CHARS = 600;
const EXCERPT_CHARS = 12_000;

const STYLE_GUIDE: Record<Style, string> = {
  step_by_step: "walk through the reasoning step by step (chain of thought), then state the answer",
  analogy: "explain it with one everyday analogy an Egyptian student knows (for example a queue at the bank)",
  example: "explain it with one small worked example with concrete values",
  definition: "give the precise definition or rule from the lecture and show how it decides the answer",
};

/** How the coach chat is told to write for a student who prefers each style. */
const COACH_GUIDE: Record<Style, string> = {
  step_by_step: "walk through the reasoning step by step",
  analogy: "use an everyday analogy before the technical explanation",
  example: "lead with a small worked example with concrete values",
  definition: "lead with the precise definition or rule, then apply it",
};

export class PreferenceError extends Error {
  constructor(public status: number, message: string) {
    super(message);
  }
}

export type Question = {
  question_id: number; course_id: number; lecture_id: number | null; topic_id: number;
  stem: string; choices: string[]; answer_index: number;
};
export type Chunk = { chunk_id: string; text: string; slide_no: number | null; topic_id: number | null };
export type Explanation = {
  explanation_id: number; question_id: number; style: Style; lang: Lang; text: string; chunk_id: string | null;
};
export type Pick = { question_id: number; chosen_style: Style; rejected_style: Style };

export interface PreferenceStore {
  question(questionId: number): Promise<Question | null>;
  requireMember(uid: string, courseId: number): Promise<void>;
  hasAnswered(uid: string, questionId: number): Promise<boolean>;
  explanations(questionId: number, lang: Lang): Promise<Explanation[]>;
  /** Inserts the rows (a row that already exists is kept) and returns every explanation of the question. */
  saveExplanations(rows: Omit<Explanation, "explanation_id">[]): Promise<Explanation[]>;
  chunks(lectureId: number): Promise<Chunk[]>;
  lectureTitle(lectureId: number): Promise<string | null>;
  picks(uid: string): Promise<Pick[]>;
  /** Recent picks of everyone else, the class prior. */
  classPicks(uid: string): Promise<Pick[]>;
  savePick(uid: string, row: { question_id: number; chosen: Explanation; rejected: Explanation }): Promise<void>;
}

/** Sends one prompt with a JSON schema and returns the parsed JSON. */
export type Llm = (prompt: string, schema: Json, temperature: number) => Promise<Json>;

// ------------------------------------------------------------------ reward model

export type Scores = Record<Style, number>;

export function zeroScores(): Scores {
  return Object.fromEntries(STYLES.map((s) => [s, 0])) as Scores;
}

function sigmoid(x: number): number {
  return 1 / (1 + Math.exp(-x));
}

/**
 * Bradley-Terry scores of the styles from preference pairs: the MAP estimate
 * with a Gaussian prior around [prior] (weight [l2]), by gradient ascent on
 *   sum log sigmoid(s_chosen - s_rejected) - l2/2 * sum (s - prior)^2.
 * The objective is concave, so this converges to the one best answer.
 */
export function fitBradleyTerry(picks: Pick[], prior: Scores = zeroScores(), l2 = PRIOR_WEIGHT, steps = 300): Scores {
  const s = { ...prior };
  const rate = 1 / (l2 + picks.length / 2 + 1);
  for (let step = 0; step < steps; step++) {
    const grad = zeroScores();
    for (const p of picks) {
      const miss = 1 - sigmoid(s[p.chosen_style] - s[p.rejected_style]);
      grad[p.chosen_style] += miss;
      grad[p.rejected_style] -= miss;
    }
    for (const style of STYLES) s[style] += rate * (grad[style] - l2 * (s[style] - prior[style]));
  }
  return s;
}

/** Styles from best to worst; ties keep the order of [STYLES]. */
export function rankStyles(scores: Scores): Style[] {
  return [...STYLES].sort((a, b) => scores[b] - scores[a] || STYLES.indexOf(a) - STYLES.indexOf(b));
}

/** The student's scores, with the other students' picks as the prior. */
export function studentScores(own: Pick[], others: Pick[]): Scores {
  const prior = fitBradleyTerry(others, zeroScores(), PRIOR_WEIGHT);
  // Keep the class prior gentle: it orders styles for a new student but a few own picks outweigh it.
  const softened = Object.fromEntries(STYLES.map((st) => [st, prior[st] / 2])) as Scores;
  return fitBradleyTerry(own, softened, PRIOR_WEIGHT);
}

// ------------------------------------------------------------------ which explanations to show

/** A stable number in [0, 1) for a string (FNV-1a), so a refetch shows the same thing. */
export function hashUnit(text: string): number {
  let h = 0x811c9dc5;
  for (let i = 0; i < text.length; i++) {
    h ^= text.charCodeAt(i);
    h = Math.imul(h, 0x01000193);
  }
  return (h >>> 0) / 2 ** 32;
}

export type Plan = { ask: boolean; styles: Style[] };

/**
 * Asks during the warm-up and then on about [ASK_RATE] of answers. A pair is
 * the student's best style against the style compared least so far (so every
 * style gets tried), in an order that does not always put the favourite first.
 */
export function planExplanations(uid: string, questionId: number, own: Pick[], scores: Scores): Plan {
  const ranked = rankStyles(scores);
  const done = own.find((p) => p.question_id === questionId);
  if (done) return { ask: false, styles: [done.chosen_style] };
  const ask = own.length < WARMUP_PICKS || hashUnit(`${uid}:${questionId}`) < ASK_RATE;
  if (!ask) return { ask: false, styles: [ranked[0]] };
  const seen = (s: Style) => own.filter((p) => p.chosen_style === s || p.rejected_style === s).length;
  const challenger = ranked.slice(1).sort((a, b) => seen(a) - seen(b) || ranked.indexOf(a) - ranked.indexOf(b))[0];
  const pair: Style[] = [ranked[0], challenger];
  return { ask: true, styles: hashUnit(`${questionId}:${uid}:order`) < 0.5 ? pair : pair.reverse() };
}

// ------------------------------------------------------------------ writing explanations

const EXPLANATION_SCHEMA = {
  type: "OBJECT",
  properties: {
    i: { type: "INTEGER", nullable: true },
    explanations: {
      type: "ARRAY",
      items: {
        type: "OBJECT",
        properties: { style: { type: "STRING" }, text: { type: "STRING" } },
        required: ["style", "text"],
      },
    },
  },
  required: ["explanations"],
};

function words(text: string): Set<string> {
  return new Set(text.toLowerCase().split(/[^\p{L}\p{N}]+/u).filter((w) => w.length > 2));
}

/** The lecture excerpts most related to the question: same topic first, then shared words. */
export function relevantChunks(question: Question, chunks: Chunk[], maxChars = EXCERPT_CHARS): Chunk[] {
  const q = words(`${question.stem} ${question.choices[question.answer_index] ?? ""}`);
  const score = (c: Chunk) =>
    (c.topic_id === question.topic_id ? 5 : 0) + [...words(c.text)].filter((w) => q.has(w)).length;
  const picked: Chunk[] = [];
  let used = 0;
  for (const c of [...chunks].sort((a, b) => score(b) - score(a))) {
    if (used + c.text.length > maxChars) continue;
    picked.push(c);
    used += c.text.length;
  }
  return picked;
}

export function explanationPrompt(question: Question, chunks: Chunk[], styles: Style[], lang: Lang): string {
  const letters = question.choices.map((c, i) => `${String.fromCharCode(65 + i)}. ${c}`).join("\n");
  const answer = question.choices[question.answer_index] ?? "";
  const excerpts = chunks.map((c, i) => `[${i}]${c.slide_no ? ` (slide ${c.slide_no})` : ""} ${c.text.replace(/\s+/g, " ")}`)
    .join("\n");
  return buildPrompt({
    role: "You explain quiz answers to an Egyptian university student.",
    task: `Explain why the right answer to this question is "${answer}". Write one explanation for each style listed in the context.`,
    rules: [
      "Base every explanation on the lecture excerpts; do not contradict them. Set i to the excerpt the explanations rest on (null if none).",
      "Each explanation is 1 to 3 short sentences, under 350 characters, plain text, no markdown.",
      "The explanations must differ in style only, not in facts, and both must be correct.",
      lang === "ar" ? "Write in Egyptian Arabic, keeping technical terms in English letters." : "Write in English.",
    ],
    context: [
      `Question: ${question.stem}`, letters, `Right answer: ${answer}`, "",
      excerpts ? `Lecture excerpts, numbered [i]:\n${excerpts}` : "There are no lecture excerpts for this question.",
      "", "Styles:", ...styles.map((s) => `- ${s}: ${STYLE_GUIDE[s]}`),
    ],
    format: "JSON with i and explanations (style, text), one per style, using the style names exactly.",
  });
}

/** Keeps only well-formed explanations in the asked styles; never trusts the model's style names blindly. */
export function parseExplanations(out: Json, styles: Style[], chunks: Chunk[]): { style: Style; text: string; chunk_id: string | null }[] {
  const i = Number(out.i);
  const chunk = Number.isInteger(i) && i >= 0 && i < chunks.length ? chunks[i] : null;
  const seen = new Set<Style>();
  const rows: { style: Style; text: string; chunk_id: string | null }[] = [];
  for (const item of Array.isArray(out.explanations) ? out.explanations as Json[] : []) {
    const style = String(item.style ?? "") as Style;
    const text = String(item.text ?? "").replace(/[*#`]+/g, "").replace(/\s+/g, " ").trim();
    if (!styles.includes(style) || seen.has(style) || !text) continue;
    seen.add(style);
    rows.push({ style, text: text.slice(0, MAX_EXPLANATION_CHARS), chunk_id: chunk?.chunk_id ?? null });
  }
  return rows;
}

// ------------------------------------------------------------------ handlers

export function parseLang(value: unknown, stem: string): Lang {
  if (value === "ar" || value === "en") return value;
  return /[\u0600-\u06FF]/.test(stem) ? "ar" : "en";
}

async function visibleQuestion(store: PreferenceStore, uid: string, questionId: number): Promise<Question> {
  const question = await store.question(questionId);
  if (!question) throw new PreferenceError(404, "Question not found");
  await store.requireMember(uid, question.course_id);
  return question;
}

async function ensureExplanations(
  store: PreferenceStore, llm: Llm, question: Question, styles: Style[], lang: Lang,
): Promise<Explanation[]> {
  const have = await store.explanations(question.question_id, lang);
  const missing = styles.filter((s) => !have.some((e) => e.style === s));
  if (!missing.length) return have;
  const chunks = question.lecture_id ? relevantChunks(question, await store.chunks(question.lecture_id)) : [];
  const out = await llm(explanationPrompt(question, chunks, missing, lang), EXPLANATION_SCHEMA, EXPLANATION_TEMPERATURE);
  const rows = parseExplanations(out, missing, chunks).map((r) => ({ ...r, question_id: question.question_id, lang }));
  return rows.length ? await store.saveExplanations(rows) : have;
}

async function sourceOf(store: PreferenceStore, question: Question, shown: Explanation[]): Promise<Json | null> {
  const ids = new Set(shown.map((e) => e.chunk_id));
  if (ids.size !== 1 || !question.lecture_id) return null;
  const chunkId = [...ids][0];
  const chunk = chunkId ? (await store.chunks(question.lecture_id)).find((c) => c.chunk_id === chunkId) : undefined;
  const title = await store.lectureTitle(question.lecture_id);
  return title ? { lecture_id: question.lecture_id, lecture_title: title, slide_no: chunk?.slide_no ?? null } : null;
}

/** `POST /quiz-questions/{id}/explanations` body `{ lang? }`, after the student answered. */
export async function explainAnswer(store: PreferenceStore, llm: Llm, uid: string, questionId: number, body: Json): Promise<Json> {
  const question = await visibleQuestion(store, uid, questionId);
  // An explanation gives the answer away, so it comes only after an answer.
  if (!await store.hasAnswered(uid, questionId)) throw new PreferenceError(409, "Answer the question first");
  const lang = parseLang(body.lang, question.stem);
  const own = await store.picks(uid);
  const scores = studentScores(own, await store.classPicks(uid));
  const plan = planExplanations(uid, questionId, own, scores);
  let all: Explanation[];
  try {
    all = await ensureExplanations(store, llm, question, plan.styles, lang);
  } catch (error) {
    console.error("explanations failed", error);
    return { question_id: questionId, ask_preference: false, explanations: [], source: null, status: "unavailable" };
  }
  const shown = plan.styles.map((s) => all.find((e) => e.style === s)).filter((e): e is Explanation => !!e);
  const ask = plan.ask && shown.length === 2;
  const list = ask ? shown : shown.slice(0, 1);
  return {
    question_id: questionId,
    ask_preference: ask,
    explanations: list.map((e, i) => ({
      explanation_id: e.explanation_id, label: ask ? String.fromCharCode(65 + i) : null, style: e.style, text: e.text,
    })),
    source: await sourceOf(store, question, list),
    status: list.length ? "ok" : "unavailable",
  };
}

function positiveId(value: unknown, name: string): number {
  const n = Number(value);
  if (!Number.isInteger(n) || n <= 0) throw new PreferenceError(422, `${name} must be a positive integer`);
  return n;
}

/** `POST /explanation-preferences` body `{ question_id, chosen_explanation_id, rejected_explanation_id }`. */
export async function recordPreference(store: PreferenceStore, uid: string, body: Json): Promise<Json> {
  const allowed = ["question_id", "chosen_explanation_id", "rejected_explanation_id"];
  for (const key of Object.keys(body)) if (!allowed.includes(key)) throw new PreferenceError(422, `Unknown field ${key}`);
  const questionId = positiveId(body.question_id, "question_id");
  const chosenId = positiveId(body.chosen_explanation_id, "chosen_explanation_id");
  const rejectedId = positiveId(body.rejected_explanation_id, "rejected_explanation_id");
  if (chosenId === rejectedId) throw new PreferenceError(422, "Pick two different explanations");
  await visibleQuestion(store, uid, questionId);
  if (!await store.hasAnswered(uid, questionId)) throw new PreferenceError(409, "Answer the question first");
  const all = [...await store.explanations(questionId, "ar"), ...await store.explanations(questionId, "en")];
  const chosen = all.find((e) => e.explanation_id === chosenId);
  const rejected = all.find((e) => e.explanation_id === rejectedId);
  if (!chosen || !rejected) throw new PreferenceError(422, "Both explanations must belong to this question");
  if (chosen.style === rejected.style) throw new PreferenceError(422, "Pick two explanations in different styles");
  await store.savePick(uid, { question_id: questionId, chosen, rejected });
  return { question_id: questionId, chosen_style: chosen.style, ...await preferenceSummary(store, uid) };
}

/** `GET /explanation-preferences`: the student's ranking of the styles. */
export async function preferenceSummary(store: PreferenceStore, uid: string): Promise<Json> {
  const own = await store.picks(uid);
  const scores = studentScores(own, await store.classPicks(uid));
  return {
    pick_count: own.length,
    preferred_style: own.length ? rankStyles(scores)[0] : null,
    ranking: rankStyles(scores).map((style) => ({
      style,
      score: Math.round(scores[style] * 1000) / 1000,
      wins: own.filter((p) => p.chosen_style === style).length,
      losses: own.filter((p) => p.rejected_style === style).length,
    })),
  };
}

/**
 * One line for the coach chat prompt, or "" until the student has picked twice
 * and one style leads. The coach then writes in the way the student finds clearer.
 */
export function coachStyleLine(own: Pick[], scores: Scores): string {
  if (own.length < 2) return "";
  const [best, second] = rankStyles(scores);
  if (scores[best] - scores[second] < 0.05) return "";
  return `- This student has picked "${best.replace(/_/g, " ")}" explanations as clearer in ${own.filter((p) => p.chosen_style === best).length} of their picks: ${COACH_GUIDE[best]}.`;
}

export async function coachStyle(store: PreferenceStore, uid: string): Promise<string> {
  try {
    const own = await store.picks(uid);
    return coachStyleLine(own, studentScores(own, await store.classPicks(uid)));
  } catch (error) {
    console.error("coach style failed", error);
    return "";
  }
}
