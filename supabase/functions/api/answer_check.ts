// Self-consistency check of quiz answer keys (review deck, App Preview sec. 6 item 1):
// Gemini answers each drafted question several times on its own, without seeing the
// key. A question is kept only when most answers land on the drafted key; otherwise
// it is dropped, so a student is never graded against a shaky key. The share of
// answers that matched is saved as the question's answer_agreement (0..1).
//
// Pure logic only: the caller passes the function that asks the model, so tests
// can use a fake one.

import { TEMPERATURE } from "./prompts/mod.ts";

export type QuizDraft = { stem: string; choices: string[]; answer_index: number; [key: string]: unknown };
export type CheckedDraft = QuizDraft & { answer_agreement: number | null };
export type SampleQuestion = { stem: string; choices: string[] };
/** Answers every question once; returns the chosen index per question (null if none). */
export type AnswerSampler = (questions: SampleQuestion[], sample: number) => Promise<(number | null)[]>;
export type AnswerCheckConfig = { samples: number; minAgreement: number; temperature: number };
export type AnswerCheckResult = { kept: CheckedDraft[]; dropped: number; samplesAnswered: number };

export const DEFAULT_CONFIG: AnswerCheckConfig = { samples: 3, minAgreement: 0.6, temperature: TEMPERATURE.answer_check };
const SEED = 42;

/** Reads ANSWER_CHECK_SAMPLES, ANSWER_CHECK_MIN_AGREEMENT and ANSWER_CHECK_TEMPERATURE. */
export function readAnswerCheckConfig(env: (name: string) => string | undefined): AnswerCheckConfig {
  const num = (name: string, fallback: number, lo: number, hi: number): number => {
    const raw = env(name);
    const value = raw === undefined || raw.trim() === "" ? NaN : Number(raw);
    return Number.isFinite(value) ? Math.min(hi, Math.max(lo, value)) : fallback;
  };
  return {
    samples: Math.round(num("ANSWER_CHECK_SAMPLES", DEFAULT_CONFIG.samples, 0, 9)),
    minAgreement: num("ANSWER_CHECK_MIN_AGREEMENT", DEFAULT_CONFIG.minAgreement, 0.5, 1),
    temperature: num("ANSWER_CHECK_TEMPERATURE", DEFAULT_CONFIG.temperature, 0, 2),
  };
}

/** A fixed shuffle of 0..n-1 for one sample and question, so each sample sees the choices in a new order. */
export function choiceOrder(n: number, sample: number, question: number): number[] {
  let state = (SEED + sample * 7919 + question * 104_729) >>> 0;
  const next = (): number => {
    state = (state + 0x6d2b79f5) >>> 0;
    let t = state;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4_294_967_296;
  };
  const order = Array.from({ length: n }, (_, i) => i);
  if (sample === 0) return order; // the first sample sees the drafted order
  for (let i = n - 1; i > 0; i--) {
    const j = Math.floor(next() * (i + 1));
    [order[i], order[j]] = [order[j], order[i]];
  }
  return order;
}

/** One sample: shows shuffled choices, maps the picks back to the drafted positions. */
async function runSample(drafts: QuizDraft[], ask: AnswerSampler, sample: number): Promise<(number | null)[]> {
  const orders = drafts.map((d, q) => choiceOrder(d.choices.length, sample, q));
  const shown = drafts.map((d, q) => ({ stem: d.stem, choices: orders[q].map((i) => d.choices[i]) }));
  const picks = await ask(shown, sample);
  return drafts.map((d, q) => {
    const pick = picks[q];
    return Number.isInteger(pick) && (pick as number) >= 0 && (pick as number) < d.choices.length
      ? orders[q][pick as number]
      : null;
  });
}

/** Keeps a draft when its key is the clear top answer and at least minAgreement of the answers chose it. */
export function judge(draft: QuizDraft, votes: (number | null)[], minAgreement: number): CheckedDraft | null {
  const counts = new Map<number, number>();
  for (const v of votes) if (v !== null) counts.set(v, (counts.get(v) ?? 0) + 1);
  const forKey = counts.get(draft.answer_index) ?? 0;
  const rival = Math.max(0, ...[...counts].filter(([choice]) => choice !== draft.answer_index).map(([, n]) => n));
  const agreement = votes.length ? forKey / votes.length : 0;
  if (forKey <= rival || agreement < minAgreement) return null;
  return { ...draft, answer_agreement: Math.round(agreement * 1000) / 1000 };
}

/**
 * Runs the samples in parallel. A sample that fails is left out; if every sample
 * fails, the drafts are kept unchecked (answer_agreement null) rather than losing
 * the whole quiz, and samplesAnswered is 0 so the caller can log it.
 */
export async function checkAnswerKeys(
  drafts: QuizDraft[],
  ask: AnswerSampler,
  config: AnswerCheckConfig,
): Promise<AnswerCheckResult> {
  if (!drafts.length || config.samples <= 0) {
    return { kept: drafts.map((d) => ({ ...d, answer_agreement: null })), dropped: 0, samplesAnswered: 0 };
  }
  const settled = await Promise.allSettled(
    Array.from({ length: config.samples }, (_, s) => runSample(drafts, ask, s)),
  );
  const answered = settled.flatMap((r) => (r.status === "fulfilled" ? [r.value] : []));
  if (!answered.length) {
    return { kept: drafts.map((d) => ({ ...d, answer_agreement: null })), dropped: 0, samplesAnswered: 0 };
  }
  const kept: CheckedDraft[] = [];
  drafts.forEach((draft, q) => {
    const checked = judge(draft, answered.map((votes) => votes[q]), config.minAgreement);
    if (checked) kept.push(checked);
  });
  return { kept, dropped: drafts.length - kept.length, samplesAnswered: answered.length };
}
