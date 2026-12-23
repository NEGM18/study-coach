// Which questions a new quiz gets (audit row 4): by lecture, by topic, the whole
// course, or a 5-question placement quiz. The rules live here, apart from the
// database calls in index.ts, so they can be unit tested with `deno test`.
//
// Sampling, in every scope:
// - questions the student has never answered come first, then ones they got wrong
//   last time, then ones they already got right, so a repeat quiz brings new questions;
// - inside each of those groups the order is random, so two quizzes differ;
// - a course quiz spreads its questions over the topics, weakest topic first;
// - a placement quiz asks one question per topic, starting with topics the student
//   has no score for, spread over the whole syllabus.

export const QUIZ_SCOPES = ["lecture", "topic", "course", "placement"] as const;
export type QuizScope = typeof QUIZ_SCOPES[number];
export const DEFAULT_QUESTION_COUNT = 5;
export const PLACEMENT_QUESTION_COUNT = 5;
export const MAX_QUESTION_COUNT = 30;
export const MAX_TOPIC_IDS = 20;

type Params = { get(name: string): string | null };

/** Bad input from the app; index.ts answers it with HTTP 422. */
export class InvalidQuizRequest extends Error {}

export interface QuizRequest {
  scope: QuizScope;
  courseId: number | null;
  lectureId: number | null;
  topicIds: number[];
  count: number;
}

/** A quiz_questions row as the app sees it (never the answer index). */
export interface Candidate {
  question_id: number;
  topic_id: number;
  lecture_id: number | null;
  stem: string;
  choices: unknown;
  answer_agreement: number | null;
}

export interface SelectionContext {
  /** Last result per question for this student: true when it was answered right. */
  lastResult: Map<number, boolean>;
  /** The student's mastery per topic; a topic with no row has never been assessed. */
  mastery: Map<number, number>;
  /** The course's topic ids in syllabus order. */
  topicOrder: number[];
  /** Random number in [0, 1); injected so tests are repeatable. */
  random: () => number;
}

function id(value: string | null, name: string): number {
  const n = Number(value);
  if (!Number.isInteger(n) || n <= 0 || n > 2_147_483_647) throw new InvalidQuizRequest(`Invalid ${name}`);
  return n;
}

function optionalId(value: string | null, name: string): number | null {
  return value === null || value === "" ? null : id(value, name);
}

function topicIdsFrom(value: string | null): number[] {
  if (value === null || value.trim() === "") return [];
  const ids = value.split(",").map((part) => id(part.trim(), "topic_id"));
  if (ids.length > MAX_TOPIC_IDS) throw new InvalidQuizRequest("Too many topic_id values");
  return [...new Set(ids)];
}

function countFrom(value: string | null, scope: QuizScope): number {
  if (value === null || value === "") {
    return scope === "placement" ? PLACEMENT_QUESTION_COUNT : DEFAULT_QUESTION_COUNT;
  }
  const n = Number(value);
  if (!Number.isInteger(n) || n < 1 || n > MAX_QUESTION_COUNT) throw new InvalidQuizRequest("Invalid count");
  return n;
}

/** Reads `GET /quiz-questions` query parameters. */
export function parseQuizRequest(params: Params): QuizRequest {
  const scope = (params.get("scope") ?? "") as QuizScope;
  if (!QUIZ_SCOPES.includes(scope)) throw new InvalidQuizRequest("Invalid scope");
  const request: QuizRequest = {
    scope,
    courseId: optionalId(params.get("course_id"), "course_id"),
    lectureId: optionalId(params.get("lecture_id"), "lecture_id"),
    topicIds: topicIdsFrom(params.get("topic_id")),
    count: countFrom(params.get("count"), scope),
  };
  if (scope === "lecture" && request.lectureId === null) throw new InvalidQuizRequest("lecture_id is required");
  if (scope !== "lecture" && request.courseId === null) throw new InvalidQuizRequest("course_id is required");
  if (scope === "topic" && !request.topicIds.length) throw new InvalidQuizRequest("topic_id is required");
  return request;
}

/** 0 never answered, 1 wrong last time, 2 right last time. */
function freshness(question: Candidate, lastResult: Map<number, boolean>): number {
  const last = lastResult.get(question.question_id);
  return last === undefined ? 0 : last ? 2 : 1;
}

function shuffled<T>(items: T[], random: () => number): T[] {
  const out = [...items];
  for (let i = out.length - 1; i > 0; i--) {
    const j = Math.floor(random() * (i + 1));
    [out[i], out[j]] = [out[j], out[i]];
  }
  return out;
}

/** Freshest first, random inside each freshness group. */
function ranked(questions: Candidate[], context: SelectionContext): Candidate[] {
  const withKey = shuffled(questions, context.random).map((q) => ({ q, key: freshness(q, context.lastResult) }));
  // Array.prototype.sort is stable, so the shuffle survives inside a group.
  return withKey.sort((a, b) => a.key - b.key).map((entry) => entry.q);
}

function byTopic(questions: Candidate[], context: SelectionContext): Map<number, Candidate[]> {
  const groups = new Map<number, Candidate[]>();
  for (const question of ranked(questions, context)) {
    const group = groups.get(question.topic_id) ?? [];
    group.push(question);
    groups.set(question.topic_id, group);
  }
  return groups;
}

/** Topics that have questions, weakest first; never-assessed topics count as weakest. */
function weakestFirst(topics: number[], context: SelectionContext): number[] {
  const order = new Map(context.topicOrder.map((topicId, i) => [topicId, i]));
  const place = (topicId: number) => order.get(topicId) ?? Number.MAX_SAFE_INTEGER;
  return [...topics].sort((a, b) => {
    const ma = context.mastery.get(a) ?? -1, mb = context.mastery.get(b) ?? -1;
    return ma !== mb ? ma - mb : place(a) - place(b) || a - b;
  });
}

/** Takes one question per topic in turn until [count] are picked. */
function roundRobin(groups: Map<number, Candidate[]>, topics: number[], count: number): Candidate[] {
  const picked: Candidate[] = [];
  const queues = topics.map((topicId) => [...(groups.get(topicId) ?? [])]);
  while (picked.length < count && queues.some((queue) => queue.length)) {
    for (const queue of queues) {
      const next = queue.shift();
      if (next) picked.push(next);
      if (picked.length >= count) break;
    }
  }
  return picked;
}

/** [count] topics spread evenly over [topics], keeping their order. */
function spread(topics: number[], count: number): number[] {
  if (topics.length <= count) return topics;
  const step = topics.length / count;
  return Array.from({ length: count }, (_, i) => topics[Math.floor(i * step)]);
}

/** Placement: one question per topic, unassessed topics first and spread over the syllabus. */
function placement(groups: Map<number, Candidate[]>, context: SelectionContext, count: number): Candidate[] {
  const order = new Map(context.topicOrder.map((topicId, i) => [topicId, i]));
  const syllabus = [...groups.keys()].sort((a, b) =>
    (order.get(a) ?? Number.MAX_SAFE_INTEGER) - (order.get(b) ?? Number.MAX_SAFE_INTEGER) || a - b
  );
  const unassessed = syllabus.filter((topicId) => !context.mastery.has(topicId));
  const assessed = weakestFirst(syllabus.filter((topicId) => context.mastery.has(topicId)), context);
  const first = spread(unassessed, count);
  const topics = [...first, ...assessed.slice(0, Math.max(0, count - first.length))];
  const picked = roundRobin(groups, topics, count);
  // Fewer topics than questions: fill from the rest of the course.
  return picked.length < count ? roundRobin(groups, [...topics, ...syllabus.filter((t) => !topics.includes(t))], count)
    : picked;
}

/**
 * The questions of one quiz. [candidates] must already be the rows the request may use
 * (one lecture's, or one course's); [request.topicIds] narrows them further.
 */
export function selectQuestions(candidates: Candidate[], request: QuizRequest, context: SelectionContext): Candidate[] {
  const wanted = new Set(request.topicIds);
  const pool = wanted.size ? candidates.filter((q) => wanted.has(q.topic_id)) : candidates;
  if (request.scope === "lecture") return ranked(pool, context).slice(0, request.count);
  const groups = byTopic(pool, context);
  if (request.scope === "placement") return placement(groups, context, request.count);
  return roundRobin(groups, weakestFirst([...groups.keys()], context), request.count);
}

/** Seeded random in [0, 1) (mulberry32), for repeatable tests. */
export function seededRandom(seed: number): () => number {
  let state = seed >>> 0;
  return () => {
    state = (state + 0x6d2b79f5) >>> 0;
    let t = state;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}
