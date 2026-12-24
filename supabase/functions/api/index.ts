// Study Coach API as a Supabase Edge Function (review build, Dec 2026).
//
// Mirrors services/api (FastAPI) under /api/v1 so the app talks to one API.
//
// The three models run in the Python worker (services/worker), reached at
// WORKER_URL: lecture jobs go to its transcribe (Model B), content filter and
// topic tagging (Model C) path, and each quiz answer goes to its mastery update
// (Model A). The worker also writes the grounded summary, quiz and flashcards with Gemini.
// Only when the worker can't be reached (or gives up on a lecture) does this
// function fall back to its own Gemini processing below (transcript, topics,
// summary, quiz and flashcards), and to the knowledge
// stub (smoothed correct rate) for mastery. jobs.payload.path says which path
// ran ("worker" or "gemini"), payload.models which model versions, and the
// lecture responses carry it as processed_by.
//
// Secrets: SUPABASE_URL, SUPABASE_ANON_KEY and SUPABASE_SERVICE_ROLE_KEY are
// provided by Supabase; GEMINI_API_KEY (and optional GEMINI_MODEL, EMBED_MODEL), WORKER_URL
// and WORKER_SECRET are set as Edge Function secrets. Nothing here is a client secret.
import { createClient } from "npm:@supabase/supabase-js@2";
import { unzipSync } from "npm:fflate@0.8.2";
import * as prefs from "./preferences.ts";
import { WorkerClient } from "./worker_client.ts";
import { cleanQuizResult, historyLimit, historySummary, InvalidQuizResult } from "./quiz_history.ts";
import * as uploads from "./resumable_uploads.ts";
import {
  buildWeek,
  type ChangeReason,
  type CoursePlanInput,
  diffWeeks,
  type ExamChange,
  hasCause,
  isRecent,
  type PlanItemRow,
  quizResults,
  type WeekDay,
} from "./plan_week.ts";
import {
  type Candidate,
  InvalidQuizRequest,
  parseQuizRequest,
  type QuizRequest,
  selectQuestions,
} from "./quiz_selection.ts";
import { type AnswerSampler, checkAnswerKeys, type QuizDraft, readAnswerCheckConfig } from "./answer_check.ts";
import { answerFeedback, draftFeedback, FEEDBACK_SCHEMA_PROPERTIES, questionForStudent } from "./quiz_feedback.ts";
import {
  FAIR_USE_CONFIG, FairUse, featureOf, llmCallRow, llmContext, supabaseUsageStore, uploadCharges, UsageLimitError,
} from "./fair_use.ts";
import { retryDecision, retryJobUpdate, retryResponse } from "./lecture_retry.ts";
import {
  isMissingFunction,
  lectureForStudent,
  newUploadResponse,
  sha256Hex,
  sharedUploadResponse,
} from "./shared_lectures.ts";
import { buildPrompt, GROUNDING_RULE, quizPrompt, TEMPERATURE } from "./prompts/mod.ts";
import { clipPart, isClipRefused, timeShift } from "./audio_clip.ts";
import { embedTexts, MEANING_CHARS, pickByMeaning, pickByWords, searchText } from "./retrieval.ts";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const SERVICE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const BUCKET = Deno.env.get("SUPABASE_LECTURE_BUCKET") ?? "lectures";
const GEMINI_KEY = Deno.env.get("GEMINI_API_KEY") ?? "";
const GEMINI_MODELS = [Deno.env.get("GEMINI_MODEL") ?? "gemini-3.5-flash", "gemini-3.5-flash-lite", "gemini-2.5-flash"];
const MAX_UPLOAD_BYTES = 50_000_000;
const INLINE_LIMIT = 4_000_000;
const GEMINI_TIMEOUT_MS = 110_000;
const PRIOR_MEAN = 0.5;
const PRIOR_STRENGTH = 2.0;
const TARGET_MASTERY = 0.75;
const MINUTES: Record<string, number> = { assess: 10, practice: 20, review: 5 };
const QUESTIONS_PER_LECTURE = 5;
const FLASHCARDS_PER_LECTURE = 8;
const CARD_FRONT_CHARS = 300;
const CARD_BACK_CHARS = 500;
// Python worker (services/worker/server.py). Without both, everything runs on the Gemini path, as before.
const WORKER_URL = Deno.env.get("WORKER_URL") ?? "";
const WORKER_SECRET = (Deno.env.get("WORKER_SECRET") ?? "").trim();
const WORKER_HEALTH_MS = 4_000;
const WORKER_QUIZ_MS = 15_000;
const WORKER_HEALTH_CACHE_MS = 30_000;
const WORKER_STALL_MS = 3 * 60_000; // a running worker job beats every 30 s; a pending one is re-woken this often
const worker = new WorkerClient(WORKER_URL, WORKER_SECRET, WORKER_HEALTH_MS, WORKER_HEALTH_CACHE_MS);
const workerConfigured = () => worker.configured();
const workerHealth = (fresh = false) => worker.health(fresh);
const workerRun = (jobId: number, timeoutMs: number) => worker.run(jobId, timeoutMs);
// Self-consistency check of answer keys (answer_check.ts). Samples, agreement and
// temperature come from Edge Function secrets/env; defaults 3, 0.6 and 0.7.
const ANSWER_CHECK = readAnswerCheckConfig((name) => Deno.env.get(name));
const ANSWER_CHECK_DEADLINE_MS = 45_000; // per sample, across every model gemini() tries
const DRAFT_EXTRA = 2; // draft a few more questions than needed, since the check drops some
// Tutor retrieval by meaning (retrieval.ts). Vectors are cached in chunk_embeddings (migration 0020).
const EMBED_MODEL = (Deno.env.get("EMBED_MODEL") ?? "").trim() || "gemini-embedding-001";
const EMBED_DIMS = 768;
const EMBED_NEW_PER_CHAT = 400; // a big course embeds over a few chats; until then the tutor uses word overlap
// A class invite opens the app at <base>/<code>; set an https page once the app has a
// verified domain (Android App Links / iOS universal links).
const INVITE_LINK_BASE = (Deno.env.get("INVITE_LINK_BASE") ?? "").trim().replace(/\/+$/, "") ||
  "studycoach://app/join";
const INVITE_CODE = /^[A-Za-z0-9 -]{4,16}$/;

const db = createClient(SUPABASE_URL, SERVICE_KEY, { auth: { persistSession: false } });
const usageStore = supabaseUsageStore(db);
const fairUse = new FairUse(FAIR_USE_CONFIG, usageStore);

type Json = Record<string, unknown>;

class HttpError extends Error {
  constructor(public status: number, message: string) {
    super(message);
  }
}

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "GET, POST, PUT, PATCH, DELETE, OPTIONS",
};

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...cors, "Content-Type": "application/json" },
  });
}

function must<T>(result: { data: T | null; error: { message: string } | null }): T {
  if (result.error) {
    console.error(result.error);
    throw new HttpError(503, "Backend temporarily unavailable");
  }
  return result.data as T;
}

function positiveInt(value: string | null | undefined, name: string): number {
  const n = Number(value);
  if (!Number.isInteger(n) || n <= 0 || n > 2_147_483_647) {
    throw new HttpError(422, `Invalid ${name}`);
  }
  return n;
}

async function userId(req: Request): Promise<string> {
  const header = req.headers.get("Authorization") ?? "";
  const token = header.replace(/^Bearer\s+/i, "");
  if (!token) throw new HttpError(401, "Valid bearer token required");
  const { data, error } = await db.auth.getUser(token);
  if (error || !data.user) throw new HttpError(401, "Valid bearer token required");
  return data.user.id;
}

async function isMember(uid: string, courseId: number): Promise<boolean> {
  const rows = must(
    await db.from("course_members").select("course_id").eq("course_id", courseId).eq("user_id", uid).limit(1),
  ) as Json[];
  return rows.length > 0;
}

async function requireMember(uid: string, courseId: number): Promise<void> {
  if (!(await isMember(uid, courseId))) throw new HttpError(403, "Course membership required");
}

async function visibleLecture(uid: string, lectureId: number): Promise<Json> {
  const rows = must(
    await db.from("lectures").select("lecture_id,course_id,title,source_type,status,created_at,storage_path,uploaded_by")
      .eq("lecture_id", lectureId).limit(1),
  ) as Json[];
  if (!rows.length || !(await isMember(uid, rows[0].course_id as number))) {
    throw new HttpError(404, "Lecture not found");
  }
  return rows[0];
}

// ------------------------------------------------------------------ courses

async function listCourses(uid: string): Promise<Json[]> {
  const courses = must(
    await db.from("courses").select("course_id,code,name,name_ar,description").order("course_id"),
  ) as Json[];
  const mine = must(await db.from("course_members").select("course_id").eq("user_id", uid)) as Json[];
  const joined = new Set(mine.map((row) => row.course_id));
  return courses.map((row) => ({ ...row, is_member: joined.has(row.course_id) }));
}

async function joinCourse(uid: string, courseId: number): Promise<Json> {
  const found = must(await db.from("courses").select("course_id").eq("course_id", courseId).limit(1)) as Json[];
  if (!found.length) throw new HttpError(404, "Course not found");
  must(
    await db.from("course_members").upsert(
      { course_id: courseId, user_id: uid, role: "student" },
      { onConflict: "course_id,user_id", ignoreDuplicates: true },
    ),
  );
  await initPlan(uid, courseId);
  return { course_id: courseId, role: "student" };
}

// ------------------------------------------------------------------ class invites

/** The course's invite code and link for a member to share; made on first use (db/migrations/0008). */
async function courseInvite(uid: string, courseId: number): Promise<Json> {
  const { data, error } = await db.rpc("api_course_invite", { p_user_id: uid, p_course_id: courseId });
  if (error?.code === "PT403") throw new HttpError(403, "Course membership required");
  const code = must({ data, error }) as Json | null;
  if (typeof code?.code !== "string") throw new HttpError(502, "Invalid response from backend");
  // expires_at is null until migration 0023 is applied.
  return {
    course_id: courseId, code: code.code, url: `${INVITE_LINK_BASE}/${code.code}`, expires_at: code.expires_at ?? null,
  };
}

async function inviteCourse(code: string): Promise<Json> {
  if (!INVITE_CODE.test(code)) throw new HttpError(422, "Invalid invite code");
  const { data, error } = await db.rpc("api_invite_course", { p_code: code });
  if (error?.code === "PT404") throw new HttpError(404, "Invite not found");
  if (error?.code === "PT410") throw new HttpError(410, "Invite expired");
  return must({ data, error }) as Json;
}

/** Which course an invite opens, so the app can ask "join this course?". */
async function invitePreview(uid: string, code: string): Promise<Json> {
  const row = await inviteCourse(code);
  return { ...row, is_member: await isMember(uid, row.course_id as number) };
}

async function joinByInvite(uid: string, code: string): Promise<Json> {
  const row = await inviteCourse(code);
  return await joinCourse(uid, row.course_id as number);
}

/** A first plan: assess every topic, as api_init_study_plan does. */
async function initPlan(uid: string, courseId: number): Promise<void> {
  const { error } = await db.rpc("api_init_study_plan", { p_user_id: uid, p_course_id: courseId });
  if (error) {
    const topics = await courseTopics(courseId);
    const existing = must(
      await db.from("study_plan_items").select("topic_id").eq("user_id", uid)
        .in("topic_id", topics.map((t) => t.topic_id)),
    ) as Json[];
    if (existing.length) return;
    must(
      await db.from("study_plan_items").upsert(
        topics.map((t, i) => ({
          user_id: uid, topic_id: t.topic_id, position: i + 1, action: "assess", minutes: MINUTES.assess, mastery: null,
        })),
        { onConflict: "user_id,topic_id", ignoreDuplicates: true },
      ),
    );
  }
}

async function nextId(table: string, column: string): Promise<number> {
  // deno-lint-ignore no-explicit-any
  const rows = must(await (db.from(table) as any).select(column).order(column, { ascending: false }).limit(1)) as Json[];
  return rows.length ? (rows[0][column] as number) + 1 : 1;
}

/** A student adds a course that isn't in the catalog. Topics come from Gemini. */
async function createCourse(uid: string, body: Json): Promise<Json> {
  const name = String(body.name ?? "").trim();
  if (!name || name.length > 120) throw new HttpError(422, "Course name is required");
  const nameAr = String(body.name_ar ?? "").trim();
  const description = String(body.description ?? "").trim().slice(0, 500);
  const courseId = await nextId("courses", "course_id");
  const code = (String(body.code ?? "").trim() ||
    name.replace(/[^A-Za-z0-9 ]/g, "").split(/\s+/).filter(Boolean).map((w) => w[0]).join("").toUpperCase() ||
    "C") + courseId;
  must(await db.from("courses").insert({ course_id: courseId, code, name, name_ar: nameAr, description }));
  const names = await draftTopics(name, description);
  let topicId = await nextId("course_topics", "topic_id");
  must(
    await db.from("course_topics").insert(
      names.map((topic) => ({ topic_id: topicId++, course_id: courseId, name: topic, description: "" })),
    ),
  );
  await joinCourse(uid, courseId);
  return { course_id: courseId, code, name, name_ar: nameAr, description, is_member: true };
}

async function draftTopics(name: string, description: string): Promise<string[]> {
  try {
    const out = await gemini([{
      text: buildPrompt({
        role: "You plan university course syllabi.",
        task: `List 6 to 8 main syllabus topics for the university course "${name}".`,
        rules: ["Use short English topic names (2-5 words) in teaching order."],
        context: description,
        format: 'Return JSON {"topics": [string]}.',
      }),
    }], undefined, TEMPERATURE.course_topics);
    const topics = (out.topics as unknown[]).map(String).map((t) => t.trim()).filter(Boolean).slice(0, 10);
    if (topics.length >= 3) return [...new Set(topics)];
  } catch (error) {
    console.error("topic draft failed", error);
  }
  return ["Introduction", "Core concepts", "Methods and techniques", "Applications", "Advanced topics", "Revision"];
}

async function courseTopics(courseId: number): Promise<Json[]> {
  return must(
    await db.from("course_topics").select("topic_id,course_id,name,description").eq("course_id", courseId)
      .order("topic_id"),
  ) as Json[];
}

// ------------------------------------------------------------------ mastery

function smoothed(correct: number, total: number): number {
  return (correct + PRIOR_STRENGTH * PRIOR_MEAN) / (total + PRIOR_STRENGTH);
}

async function readiness(uid: string, courseId: number, topicIds: number[]): Promise<Json> {
  const topics = await courseTopics(courseId);
  const ids = topicIds.length ? new Set(topicIds) : new Set(topics.map((t) => t.topic_id as number));
  const known = new Set(topics.map((t) => t.topic_id as number));
  for (const id of ids) if (!known.has(id)) throw new HttpError(422, "All readiness topics must belong to the requested course");
  const rows = must(
    await db.from("topic_mastery").select("topic_id,mastery").eq("user_id", uid).in("topic_id", [...ids]),
  ) as Json[];
  const scores = rows.map((r) => r.mastery as number);
  return {
    score: scores.length ? scores.reduce((a, b) => a + b, 0) / scores.length : null,
    coverage: ids.size ? rows.length / ids.size : 0,
    assessed_topic_count: rows.length,
    topic_count: ids.size,
  };
}

/** What the worker does for a quiz_attempt job, done right away. */
async function updateMastery(
  uid: string, courseId: number, topicId: number, jobId: number, note: string | null = null,
): Promise<void> {
  const attempts = must(
    await db.from("quiz_attempts").select("is_correct").eq("user_id", uid).eq("topic_id", topicId),
  ) as Json[];
  const correct = attempts.filter((a) => a.is_correct).length;
  const mastery = smoothed(correct, attempts.length);
  const topics = await courseTopics(courseId);
  const topicIds = topics.filter((t) => String(t.name).trim().toLowerCase() !== "other").map((t) => t.topic_id as number);
  for (let tries = 0; tries < 3; tries++) {
    const current = must(
      await db.from("topic_mastery").select("topic_id,mastery,updated_at").eq("user_id", uid)
        .in("topic_id", topics.map((t) => t.topic_id)),
    ) as Json[];
    const seen: Record<string, string> = {};
    const scores = new Map<number, number>();
    for (const row of current) {
      seen[String(row.topic_id)] = row.updated_at as string;
      scores.set(row.topic_id as number, row.mastery as number);
    }
    scores.set(topicId, mastery);
    const { error } = await db.rpc("worker_save_mastery_and_plan", {
      p_user_id: uid, p_course_id: courseId, p_topic_id: topicId, p_mastery: mastery,
      p_seen_updates: seen, p_items: buildPlan(topicIds, scores),
    });
    if (!error) break;
    console.error("save mastery failed", error);
  }
  await db.from("jobs").update({ status: "done", updated_at: new Date().toISOString(), error: note?.slice(0, 500) ?? null })
    .eq("job_id", jobId);
}

/** ml_core/knowledge/study_plan.py: weakest first, unassessed ranked by discounted readiness. */
function buildPlan(topicIds: number[], scores: Map<number, number>): Json[] {
  const assessed = topicIds.filter((id) => scores.has(id));
  const mean = assessed.length ? assessed.reduce((s, id) => s + scores.get(id)!, 0) / assessed.length : 0;
  const unassessed = mean * (topicIds.length ? assessed.length / topicIds.length : 0);
  const ordered = [...topicIds].sort((a, b) => {
    const ka = scores.get(a) ?? unassessed, kb = scores.get(b) ?? unassessed;
    if (ka !== kb) return ka - kb;
    const ha = scores.has(a) ? 1 : 0, hb = scores.has(b) ? 1 : 0;
    return ha !== hb ? ha - hb : a - b;
  });
  return ordered.map((topicId, i) => {
    const score = scores.get(topicId);
    const action = score === undefined ? "assess" : score < TARGET_MASTERY ? "practice" : "review";
    return { topic_id: topicId, position: i + 1, action, minutes: MINUTES[action], mastery: score ?? null };
  });
}

/** Model A on the worker; the stub here only when the worker can't take the job. */
async function masteryUpdate(uid: string, courseId: number, topicId: number, jobId: number): Promise<string> {
  let reason = "no worker configured";
  if (workerConfigured()) {
    const health = await workerHealth();
    reason = health.ok ? "worker failed" : `worker unreachable (${health.reason})`;
    if (health.ok) {
      const answer = await workerRun(jobId, WORKER_QUIZ_MS);
      if (answer?.status === 200) {
        const models = answer.body.models as Json | undefined;
        console.log(`quiz job ${jobId}: mastery on the worker path (knowledge ${models?.knowledge ?? "?"})`);
        return "worker";
      }
      if (answer?.status === 409) return "worker"; // its poll loop took the job first
      if (!answer) reason = `worker unreachable (${worker.last?.reason ?? "no answer"})`;
    }
  }
  // Take the job only if nobody has it: a slow worker that already claimed it will still save Model A's score.
  const { data } = await db.from("jobs").update({ status: "running", updated_at: now() })
    .eq("job_id", jobId).eq("status", "pending").select("job_id");
  if (!data?.length) {
    console.log(`quiz job ${jobId}: left to the worker, which already has it`);
    return "worker";
  }
  console.warn(`quiz job ${jobId}: mastery from the knowledge stub (${reason})`);
  await updateMastery(uid, courseId, topicId, jobId, `fallback: knowledge stub (${reason})`);
  return "stub";
}

async function recordAttempt(uid: string, body: Json): Promise<Json> {
  const allowed = ["question_id", "attempt_order", "selected_index", "response_time_ms", "attempt_count", "hint_count"];
  for (const key of Object.keys(body)) if (!allowed.includes(key)) throw new HttpError(422, `Unknown field ${key}`);
  // The app numbers answers per quiz (1, 2, ...), but the table keeps one
  // sequence per student, so the server assigns the next number.
  const last = must(
    await db.from("quiz_attempts").select("attempt_order").eq("user_id", uid)
      .order("attempt_order", { ascending: false }).limit(1),
  ) as Json[];
  const order = last.length ? (last[0].attempt_order as number) + 1 : 1;
  const { data, error } = await db.rpc("api_record_quiz_attempt", {
    p_user_id: uid,
    p_question_id: body.question_id,
    p_attempt_order: order,
    p_selected_index: body.selected_index,
    p_response_time_ms: body.response_time_ms ?? null,
    p_attempt_count: body.attempt_count ?? 1,
    p_hint_count: body.hint_count ?? 0,
  });
  if (error) {
    const code = String(error.code ?? "");
    if (code === "PT404") throw new HttpError(404, "Question not found");
    if (code === "PT409") throw new HttpError(409, "An attempt with this order already exists");
    if (code === "PT422") throw new HttpError(422, "The selected answer or request data is invalid");
    console.error(error);
    throw new HttpError(503, "Backend temporarily unavailable");
  }
  const result = data as Json;
  // select("*"): before migration 0018 there is no hint, explanation or chunk_id column.
  const question = must(
    await db.from("quiz_questions").select("*").eq("question_id", body.question_id).limit(1),
  ) as Json[];
  const by = await masteryUpdate(uid, question[0].course_id as number, result.topic_id as number, result.job_id as number);
  return { ...result, mastery_by: by, ...(await feedbackFor(question[0])) };
}

/** The right choice, why, and the lecture part to read, sent after the answer is graded. */
async function feedbackFor(question: Json): Promise<Json> {
  const chunkId = question.chunk_id as string | null | undefined;
  if (!chunkId) return answerFeedback(question, null, null);
  const chunks = must(
    await db.from("lecture_chunks").select("chunk_id,lecture_id,text,start_s,end_s,slide_no").eq("chunk_id", chunkId).limit(1),
  ) as Json[];
  const lectures = chunks.length
    ? must(
      await db.from("lectures").select("lecture_id,title,source_type").eq("lecture_id", chunks[0].lecture_id).limit(1),
    ) as Json[]
    : [];
  return answerFeedback(question, chunks[0], lectures[0]);
}

// ------------------------------------------------------------------ quiz questions


/**
 * `GET /quiz-questions`: the questions of a new quiz by lecture, topic(s), the whole
 * course or a 5-question placement quiz, sampled by quiz_selection.ts.
 */
async function quizQuestions(uid: string, params: URLSearchParams): Promise<Json> {
  let request: QuizRequest;
  try {
    request = parseQuizRequest(params);
  } catch (error) {
    if (error instanceof InvalidQuizRequest) throw new HttpError(422, error.message);
    throw error;
  }
  let courseId = request.courseId;
  if (request.lectureId !== null) {
    const lecture = await visibleLecture(uid, request.lectureId);
    if (courseId !== null && lecture.course_id !== courseId) throw new HttpError(404, "Lecture not found");
    courseId = lecture.course_id as number;
  }
  await requireMember(uid, courseId!);
  const topics = await courseTopics(courseId!);
  const topicOrder = topics.map((t) => t.topic_id as number);
  const known = new Set(topicOrder);
  if (request.topicIds.some((topicId) => !known.has(topicId))) {
    throw new HttpError(422, "All topic_id values must belong to the course");
  }
  // deno-lint-ignore no-explicit-any
  // select("*") so hint and chunk_id come along once 0018 is applied; questionForStudent drops the key.
  let query: any = db.from("quiz_questions").select("*").eq("course_id", courseId);
  if (request.lectureId !== null) query = query.eq("lecture_id", request.lectureId);
  if (request.topicIds.length) query = query.in("topic_id", request.topicIds);
  const candidates = (must(await query.order("question_id")) as Json[]).map((row) =>
    ({ ...questionForStudent(row), lecture_id: row.lecture_id ?? null }) as unknown as Candidate
  );
  const picked = selectQuestions(candidates, request, {
    lastResult: await lastResults(uid, candidates.map((c) => c.question_id)),
    mastery: await masteryMap(uid, topicOrder),
    topicOrder,
    random: Math.random,
  });
  return {
    scope: request.scope,
    course_id: courseId,
    lecture_id: request.lectureId,
    topic_ids: request.topicIds,
    requested: request.count,
    available: candidates.length,
    questions: picked,
  };
}

/** The student's latest result per question, newest attempt winning. */
async function lastResults(uid: string, questionIds: number[]): Promise<Map<number, boolean>> {
  const results = new Map<number, boolean>();
  if (!questionIds.length) return results;
  const rows = must(
    await db.from("quiz_attempts").select("question_id,is_correct,attempt_order").eq("user_id", uid)
      .in("question_id", questionIds).order("attempt_order"),
  ) as Json[];
  for (const row of rows) results.set(row.question_id as number, row.is_correct === true);
  return results;
}

async function masteryMap(uid: string, topicIds: number[]): Promise<Map<number, number>> {
  if (!topicIds.length) return new Map();
  const rows = must(
    await db.from("topic_mastery").select("topic_id,mastery").eq("user_id", uid).in("topic_id", topicIds),
  ) as Json[];
  return new Map(rows.map((row) => [row.topic_id as number, row.mastery as number]));
}

// ------------------------------------------------------------------ lectures

const UPLOAD_TYPES: Record<string, Record<string, string>> = {
  pdf: { "application/pdf": "pdf" },
  slides: {
    "application/vnd.ms-powerpoint": "ppt",
    "application/vnd.openxmlformats-officedocument.presentationml.presentation": "pptx",
    "application/pdf": "pdf",
  },
  audio: {
    "audio/aac": "aac", "audio/flac": "flac", "audio/mp4": "m4a", "audio/m4a": "m4a", "audio/x-m4a": "m4a",
    "audio/mpeg": "mp3", "audio/wav": "wav", "audio/x-wav": "wav", "audio/ogg": "ogg", "audio/webm": "webm",
    "video/mp4": "mp4", "video/quicktime": "mov", "video/webm": "webm", "video/3gpp": "3gp",
  },
};
const MEDIA_BY_EXTENSION: Record<string, string> = {
  pdf: "application/pdf", ppt: "application/vnd.ms-powerpoint",
  pptx: "application/vnd.openxmlformats-officedocument.presentationml.presentation",
  aac: "audio/aac", flac: "audio/flac", m4a: "audio/mp4", mp3: "audio/mpeg", wav: "audio/wav", ogg: "audio/ogg",
  webm: "audio/webm", mp4: "video/mp4", mov: "video/quicktime", "3gp": "video/3gpp",
};

async function uploadLecture(req: Request, uid: string, url: URL): Promise<Json> {
  const courseId = positiveInt(url.searchParams.get("course_id"), "course_id");
  const title = (url.searchParams.get("title") ?? "").trim();
  const sourceType = url.searchParams.get("source_type") ?? "";
  if (!title || title.length > 200) throw new HttpError(422, "Lecture title is required");
  if (!(sourceType in UPLOAD_TYPES)) throw new HttpError(422, "Invalid source_type");
  await requireMember(uid, courseId);
  const media = (req.headers.get("content-type") ?? "").split(";")[0].trim().toLowerCase();
  const extension = UPLOAD_TYPES[sourceType][media];
  if (!extension) throw new HttpError(415, "Unsupported content type for this lecture source");
  const bytes = new Uint8Array(await req.arrayBuffer());
  return await acceptLecture(req, uid, courseId, title, sourceType, media, extension, bytes);
}

/** Checks, stores and queues a lecture's bytes: from POST /lectures, or a finished resumable upload. */
async function acceptLecture(
  req: Request, uid: string, courseId: number, title: string, sourceType: string, media: string, extension: string,
  bytes: Uint8Array<ArrayBuffer>,
): Promise<Json> {
  if (!bytes.length) throw new HttpError(422, "Lecture content is required");
  if (bytes.length > MAX_UPLOAD_BYTES) throw new HttpError(413, "Lecture exceeds the upload limit");
  // A classmate already uploaded this exact file: share their lecture, store and process nothing.
  const hash = await sha256Hex(bytes);
  const shared = await shareLecture(uid, courseId, sourceType, hash);
  if (shared) return await sharedUpload(shared);
  const path = `${courseId}/${crypto.randomUUID().replaceAll("-", "")}.${extension}`;
  // Fair use: charged to this student because this upload starts processing. Refunded if it doesn't start.
  await fairUse.charge(uid, uploadCharges(FAIR_USE_CONFIG, sourceType, sourceType === "audio" ? audioDuration(bytes) : null, bytes.length), path);
  const stored = await db.storage.from(BUCKET).upload(path, bytes, { contentType: media, upsert: false });
  if (stored.error) await fairUse.release(uid, path);
  must(stored);
  let queued: Json;
  try {
    queued = await enqueueLecture(uid, courseId, title, sourceType, path, hash);
  } catch (err) {
    await fairUse.release(uid, path);
    throw err;
  }
  if (queued.is_shared === true) {
    // A classmate's upload of the same file landed first: drop this copy, follow theirs, and charge nothing.
    await db.storage.from(BUCKET).remove([path]);
    await fairUse.release(uid, path);
    return await sharedUpload(queued);
  }
  await fairUse.attachLecture(uid, path, queued.lecture_id as number);
  // Marked for the worker before anyone can poll it, so this function's own processing leaves it alone.
  const route = workerConfigured() ? "worker" : "gemini";
  await db.from("jobs").update({ payload: { stage: "queued", media, stage_at: now(), path: route } })
    .eq("job_id", queued.job_id);
  const auth = req.headers.get("Authorization") ?? "";
  const lectureId = queued.lecture_id as number;
  // @ts-ignore EdgeRuntime is provided by Supabase Edge Functions.
  EdgeRuntime.waitUntil(route === "worker" ? handToWorker(lectureId, auth) : runJob(lectureId, auth, bytes));
  return newUploadResponse(queued);
}

// --- shared processing for a class (shared_lectures.ts, migration 0014)

/** The class's lecture for this exact file, or null. Null too when migration 0014 isn't applied yet. */
async function shareLecture(uid: string, courseId: number, sourceType: string, hash: string): Promise<Json | null> {
  const { data, error } = await db.rpc("api_share_lecture", {
    p_user_id: uid, p_course_id: courseId, p_source_type: sourceType, p_content_sha256: hash,
  });
  if (error) {
    if (!isMissingFunction(error)) console.error("shared lecture lookup failed", error);
    return null; // never block an upload on the lookup: process the file as a new lecture
  }
  return (data as Json | null) ?? null;
}

/** Stores a new lecture and its job (or finds a classmate's that won a race). */
async function enqueueLecture(
  uid: string, courseId: number, title: string, sourceType: string, path: string, hash: string,
): Promise<Json> {
  const args = { p_user_id: uid, p_course_id: courseId, p_title: title, p_source_type: sourceType, p_storage_path: path };
  let { data, error } = await db.rpc("api_enqueue_lecture_shared", { ...args, p_content_sha256: hash });
  if (error && isMissingFunction(error)) ({ data, error } = await db.rpc("api_enqueue_lecture", args));
  if (error) {
    await db.storage.from(BUCKET).remove([path]);
    console.error(error);
    throw new HttpError(503, "Backend temporarily unavailable");
  }
  return data as Json;
}

async function sharedUpload(shared: Json): Promise<Json> {
  const job = await latestJob(shared.lecture_id as number);
  console.log(`lecture ${shared.lecture_id}: shared with a classmate's upload, nothing processed again`);
  return sharedUploadResponse(shared, (job?.payload?.stage as string | undefined) ?? null);
}

// --- resumable uploads (resumable_uploads.ts): the app sends a lecture in parts and resumes after a drop.
// Parts sit in the lecture bucket under uploads/<user>/; the upload_id is a signed ticket, so no table.

const partStore: uploads.PartStore = {
  async put(path, bytes, media) {
    must(await db.storage.from(BUCKET).upload(path, bytes, { contentType: media, upsert: true }));
  },
  async list(folder) {
    const rows = must(await db.storage.from(BUCKET).list(folder, { limit: 1000 })) as Array<
      { name: string; id: string | null; metadata: { size?: number } | null }
    >;
    // Supabase lists a sub-folder with a null id.
    return rows.map((f) => ({ name: f.name, size: f.id === null ? null : Number(f.metadata?.size ?? 0) }));
  },
  async get(path) {
    const { data, error } = await db.storage.from(BUCKET).download(path);
    if (error || !data) {
      console.error(error);
      throw new HttpError(503, "Backend temporarily unavailable");
    }
    return new Uint8Array(await data.arrayBuffer());
  },
  async remove(paths) {
    must(await db.storage.from(BUCKET).remove(paths));
  },
};

const nowSeconds = () => Math.floor(Date.now() / 1000);

function lectureTitle(url: URL): string {
  const title = (url.searchParams.get("title") ?? "").trim();
  if (!title || title.length > 200) throw new HttpError(422, "Lecture title is required");
  return title;
}

/** `POST /lectures/uploads`: checks the lecture like POST /lectures would, before any byte is sent. */
async function startUpload(req: Request, uid: string, url: URL): Promise<Json> {
  const courseId = positiveInt(url.searchParams.get("course_id"), "course_id");
  lectureTitle(url);
  const sourceType = url.searchParams.get("source_type") ?? "";
  if (!(sourceType in UPLOAD_TYPES)) throw new HttpError(422, "Invalid source_type");
  await requireMember(uid, courseId);
  const media = (req.headers.get("content-type") ?? "").split(";")[0].trim().toLowerCase();
  const extension = UPLOAD_TYPES[sourceType][media];
  if (!extension) throw new HttpError(415, "Unsupported content type for this lecture source");
  const size = positiveInt(url.searchParams.get("size"), "size");
  if (size > MAX_UPLOAD_BYTES) throw new HttpError(413, "Lecture exceeds the upload limit");
  // Fair use: refuse before any byte is sent when the limit is already reached (estimated from the
  // size). Nothing is recorded here; the real charge comes at complete, like POST /lectures.
  for (const c of uploadCharges(FAIR_USE_CONFIG, sourceType, null, size)) await fairUse.check(uid, c.metric, c.amount);
  try {
    await uploads.sweepExpired(partStore, uid, nowSeconds());
  } catch (error) {
    console.error("sweeping old uploads failed", error); // never block a new upload on cleanup
  }
  const ticket = uploads.newTicket(
    { uid, course_id: courseId, source_type: sourceType, media, extension, size },
    nowSeconds(),
  );
  return { upload_id: await uploads.signTicket(ticket, SERVICE_KEY), ...(await uploads.uploadState(partStore, ticket)) };
}

async function uploadTicket(uid: string, token: string): Promise<uploads.UploadTicket> {
  return await uploads.readTicket(token, SERVICE_KEY, uid, nowSeconds());
}

/** `PUT /lectures/uploads/{id}/parts/{n}`: one part; sending it again replaces it. */
async function putUploadPart(req: Request, uid: string, token: string, index: number): Promise<Json> {
  const ticket = await uploadTicket(uid, token);
  uploads.partLength(ticket, index); // 422 before reading the body
  await uploads.putPart(partStore, ticket, index, new Uint8Array(await req.arrayBuffer()));
  return { part: index, stored: true };
}

/** `POST /lectures/uploads/{id}/complete`: joins the parts and queues the lecture like POST /lectures. */
async function completeUpload(req: Request, uid: string, token: string, url: URL): Promise<Json> {
  const ticket = await uploadTicket(uid, token);
  const title = lectureTitle(url);
  await requireMember(uid, ticket.course_id);
  const earlier = await uploads.completedLecture(partStore, ticket);
  if (earlier !== null) {
    // The first complete went through but its answer was lost on the way back. It was charged
    // then; this returns its lecture without running acceptLecture, so nothing is charged again.
    return newUploadResponse({ lecture_id: earlier, status: "pending", title });
  }
  const bytes = await uploads.joinParts(partStore, ticket);
  const result = await acceptLecture(
    req, uid, ticket.course_id, title, ticket.source_type, ticket.media, ticket.extension, bytes,
  );
  try {
    await uploads.markCompleted(partStore, ticket, result.lecture_id as number);
  } catch (error) {
    console.error("clearing upload parts failed", error); // the expiry sweep removes them later
  }
  return result;
}

// Processing runs in stages, saved in jobs.payload so any invocation can resume it:
//   queued -> reading (extract slide/page text, or transcribe audio window by window)
//          -> topics (tag every excerpt with a syllabus topic)
//          -> summary (study points and quiz questions) -> done
// A worker holds a lease and beats every 15 s. Edge Functions stop after 150 s, so a
// worker hands off to a fresh invocation after ~95 s, and any status poll resumes a
// job whose worker stopped beating.
const STAGES = ["queued", "reading", "topics", "summary", "done"];
const HEARTBEAT_MS = 15_000;
const STALL_MS = 60_000;
const SLICE_BUDGET_MS = 95_000;
const GIVE_UP_MS = 25 * 60_000;
const AUDIO_WINDOW_S = 600;
const AUDIO_PARALLEL = 3;
const AUDIO_GAP_S = 20; // a window whose transcript ends this far before the window end is asked again from there
const AUDIO_GAP_TRIES = 3;
const MAX_STAGE_ERRORS = 2;

type Job = {
  job_id: number; lecture_id: number; status: string; tries: number; payload: Json; updated_at: string; created_at: string;
  error?: string | null;
};
type Lecture = { lecture_id: number; course_id: number; title: string; source_type: string; storage_path: string };
type Segment = { start_s: number | null; end_s: number | null; slide_no: number | null; text: string; lang: string };
type Work = { job: Job; lease: string; lecture: Lecture; topics: Json[]; bytes?: Uint8Array; started: number };

function now(): string {
  return new Date().toISOString();
}

async function latestJob(lectureId: number): Promise<Job | null> {
  const rows = must(
    await db.from("jobs").select("job_id,lecture_id,status,tries,payload,updated_at,created_at,error")
      .eq("lecture_id", lectureId).neq("job_type", "quiz_attempt").order("job_id", { ascending: false }).limit(1),
  ) as Job[];
  return rows[0] ?? null;
}

function isStalled(job: Job): boolean {
  if (job.status === "done" || job.status === "failed") return false;
  const lease = job.payload?.lease as string | undefined;
  return !lease || Date.now() - Date.parse(job.updated_at) > STALL_MS;
}

/** Takes the job's lease if nobody holds a live one. Returns the claimed job or null. */
async function claimJob(lectureId: number): Promise<{ job: Job; lease: string } | null> {
  const job = await latestJob(lectureId);
  if (!job || job.payload?.path === "worker" || !isStalled(job)) return null;
  const lease = crypto.randomUUID();
  const payload = { ...(job.payload ?? {}), lease };
  const { data } = await db.from("jobs")
    .update({ payload, status: "running", tries: job.tries + 1, updated_at: now() })
    .eq("job_id", job.job_id).eq("updated_at", job.updated_at).select("job_id");
  if (!data?.length) return null;
  return { job: { ...job, payload, status: "running", tries: job.tries + 1 }, lease };
}

async function savePayload(work: Work, patch: Json): Promise<void> {
  work.job.payload = { ...work.job.payload, ...patch };
  const { error } = await db.from("jobs").update({ payload: work.job.payload, updated_at: now() })
    .eq("job_id", work.job.job_id).eq("payload->>lease", work.lease);
  if (error) console.error("job save failed", error);
}

async function setStage(work: Work, stage: string, extra: Json = {}): Promise<void> {
  await savePayload(work, { stage, stage_at: now(), stage_errors: 0, ...extra });
}

/** Runs the job from its current stage until done or out of time. Safe to call from any request. */
/** Runs a lecture job; its Gemini calls are tracked against the lecture (and so its uploader). */
function runJob(lectureId: number, auth: string, bytes?: Uint8Array): Promise<void> {
  return llmContext.run({ feature: "lecture_processing", lectureId }, () => runLectureJob(lectureId, auth, bytes));
}

async function runLectureJob(lectureId: number, auth: string, bytes?: Uint8Array): Promise<void> {
  const claimed = await claimJob(lectureId);
  if (!claimed) return;
  const lectureRows = must(
    await db.from("lectures").select("lecture_id,course_id,title,source_type,storage_path").eq("lecture_id", lectureId).limit(1),
  ) as Lecture[];
  if (!lectureRows.length) return;
  const work: Work = {
    ...claimed, lecture: lectureRows[0], topics: await courseTopics(lectureRows[0].course_id), bytes, started: Date.now(),
  };
  const beat = setInterval(() => {
    db.from("jobs").update({ updated_at: now() }).eq("job_id", work.job.job_id).eq("payload->>lease", work.lease)
      .then(() => {}, () => {});
  }, HEARTBEAT_MS);
  try {
    await db.from("lectures").update({ status: "processing" }).eq("lecture_id", lectureId);
    const geminiFrom = (work.job.payload.gemini_at as string | undefined) ?? work.job.created_at;
    if (Date.now() - Date.parse(geminiFrom) > GIVE_UP_MS) {
      await finishWithFallback(work, "timed out");
      return;
    }
    while (!["done", "failed"].includes(work.job.payload.stage as string)) {
      if (Date.now() - work.started > SLICE_BUDGET_MS) {
        await handOff(work, auth);
        return;
      }
      await runStage(work);
    }
  } catch (error) {
    console.error("lecture job crashed", error);
  } finally {
    clearInterval(beat);
  }
}

async function runStage(work: Work): Promise<void> {
  const stage = (work.job.payload.stage as string) ?? "queued";
  try {
    if (stage === "queued") await setStage(work, "reading");
    else if (stage === "reading") await readLecture(work);
    else if (stage === "topics") await tagTopics(work);
    else if (stage === "summary") await writeSummary(work);
    else await setStage(work, "done");
  } catch (error) {
    const errors = ((work.job.payload.stage_errors as number) ?? 0) + 1;
    console.error(`lecture ${work.lecture.lecture_id} stage ${stage} failed (${errors})`, error);
    await savePayload(work, { stage_errors: errors, last_error: String(error).slice(0, 300) });
    if (errors < MAX_STAGE_ERRORS) {
      await new Promise((r) => setTimeout(r, 2000));
      return;
    }
    await fallbackStage(work, stage);
  }
}

/** Gives the rest of the work to a fresh invocation (new 150 s budget). */
async function handOff(work: Work, auth: string): Promise<void> {
  await savePayload(work, { lease: null });
  if (!auth) return; // the next status poll resumes it
  try {
    await fetch(`${SUPABASE_URL}/functions/v1/api/v1/lectures/${work.lecture.lecture_id}/process`, {
      method: "POST", headers: { Authorization: auth },
    });
  } catch (error) {
    console.error("hand-off failed; a status poll will resume", error);
  }
}

// --- stage 1: reading

async function lectureBytes(work: Work): Promise<Uint8Array> {
  if (work.bytes) return work.bytes;
  const { data, error } = await db.storage.from(BUCKET).download(work.lecture.storage_path);
  if (error || !data) throw new Error(`download failed: ${error?.message}`);
  work.bytes = new Uint8Array(await data.arrayBuffer());
  return work.bytes;
}

function lectureMedia(work: Work): string {
  const stored = work.job.payload.media as string | undefined;
  if (stored) return stored;
  const extension = work.lecture.storage_path.split(".").pop() ?? "";
  return MEDIA_BY_EXTENSION[extension] ?? "application/pdf";
}

async function readLecture(work: Work): Promise<void> {
  if (work.lecture.source_type === "audio") return await transcribeAudio(work);
  const media = lectureMedia(work);
  let segments: Segment[];
  if (media.endsWith("presentationml.presentation")) {
    segments = pptxSegments(await lectureBytes(work));
  } else if (media === "application/vnd.ms-powerpoint") {
    throw new Error("Old .ppt files can't be read; export the slides as PDF or .pptx");
  } else {
    const file = await geminiFilePart(media, await lectureBytes(work), false);
    const out = await gemini([file, {
      text: buildPrompt({
        role: "You read university lecture slides and PDFs into plain text.",
        task: `This is a university lecture (slides or PDF) titled "${work.lecture.title}". Return one segment per slide or page, in order.`,
        rules: [
          "slide_no starts from 1; text is the slide's readable text (title, bullets, formulas written in plain text, table contents).",
          "Keep the original language; do not translate.",
        ],
        format: "JSON segments: slide_no, text, lang ('ar', 'en' or 'mixed'). Return JSON only.",
      }),
    }], SEGMENTS_SCHEMA, TEMPERATURE.slides_text);
    segments = ((out.segments as Segment[]) ?? []).map((s, i) => ({ ...s, start_s: null, end_s: null, slide_no: s.slide_no ?? i + 1 }));
  }
  segments = segments.filter((s) => s.text?.trim());
  if (!segments.length) throw new Error("No readable text in this file");
  await replaceChunks(work, segments.slice(0, 400), (i) => `l${work.lecture.lecture_id}_s${String(i + 1).padStart(3, "0")}`);
  await setStage(work, "topics");
}

async function transcribeAudio(work: Work): Promise<void> {
  const media = lectureMedia(work);
  const p = work.job.payload;
  if (!p.file_uri || Date.now() - Date.parse((p.file_at as string) ?? "1970-01-01") > 40 * 3600_000) {
    const bytes = await lectureBytes(work);
    const part = await geminiFilePart(media, bytes, true);
    const duration = audioDuration(bytes) ?? await geminiDuration(part);
    await savePayload(work, {
      file_uri: (part.file_data as Json).file_uri, file_mime: (part.file_data as Json).mime_type, file_at: now(),
      duration_s: duration, next_s: (p.next_s as number) ?? 0,
    });
  }
  const duration = Math.max(1, Number(work.job.payload.duration_s) || AUDIO_WINDOW_S);
  const file = { file_data: { mime_type: work.job.payload.file_mime, file_uri: work.job.payload.file_uri } };
  let next = Number(work.job.payload.next_s) || 0;
  // gaps: [start, end, tries] parts of a window the model stopped short of; asked again before moving on.
  const gaps = ((work.job.payload.gaps as number[][]) ?? []).map((g) => [...g]);
  while (next < duration || gaps.length) {
    if (Date.now() - work.started > SLICE_BUDGET_MS) return;
    const tasks: number[][] = gaps.splice(0, AUDIO_PARALLEL);
    for (let s = next; s < duration && tasks.length < AUDIO_PARALLEL; s += AUDIO_WINDOW_S) {
      tasks.push([s, Math.min(s + AUDIO_WINDOW_S, duration), 0]);
      next = Math.min(s + AUDIO_WINDOW_S, duration);
    }
    const results = await Promise.all(tasks.map(([a, b]) => transcribeWindow(work, file, a, b, duration)));
    for (const [k, segments] of results.entries()) {
      const [a, b, tries] = tasks[k];
      const prefix = `l${work.lecture.lecture_id}_s${String(Math.floor(a)).padStart(5, "0")}`;
      await replaceChunks(work, segments, (i) => `${prefix}${String(i + 1).padStart(3, "0")}`, prefix);
      const covered = Math.max(a, ...segments.map((s) => Number(s.end_s) || a));
      if (segments.length && b - covered > AUDIO_GAP_S && covered > a + 5 && tries < AUDIO_GAP_TRIES) {
        gaps.push([Math.floor(covered), b, tries + 1]);
      }
    }
    await savePayload(work, { next_s: next, gaps, stage_errors: 0 });
  }
  if (!(await lectureChunks(work.lecture.lecture_id)).length) throw new Error("No speech found in the recording");
  await setStage(work, "topics");
}

async function transcribeWindow(work: Work, file: Json, start: number, end: number, duration: number): Promise<Segment[]> {
  if (start === 0 && end >= duration) return await transcribePart(work, file, start, end, "the whole recording", true);
  const range = `${clock(start)} to ${clock(end)} (MM:SS)`;
  try {
    return await transcribePart(work, clipPart(file, start, end), start, end,
      `all of the attached audio. It is the part of the recording from ${range}`, true);
  } catch (error) {
    if (!isClipRefused(error)) throw error;
    console.warn(`lecture ${work.lecture.lecture_id}: Gemini refused an audio part; sending the whole recording`, String(error).slice(0, 300));
    return await transcribePart(work, file, start, end, `only the part from ${range}`, false);
  }
}

/** Transcribes `audio`; `fromPart` asks for times from the start of the attached part, not of the recording. */
async function transcribePart(work: Work, audio: Json, start: number, end: number, what: string, fromPart: boolean): Promise<Segment[]> {
  const out = await gemini([audio, {
    text: buildPrompt({
      role: "You transcribe recorded university lectures, often Egyptian Arabic mixed with English terms.",
      task: `This is a recorded university lecture titled "${work.lecture.title}". Transcribe ${what}.`,
      rules: [
        "Write what the speaker says in the script they say it in: do not translate, correct grammar or convert dialect to Modern Standard Arabic.",
        `Transcribe every sentence up to ${fromPart ? "the end of the attached audio" : clock(end)}; do not summarise, skip parts or stop early.`,
        `Split it into segments of 10-40 seconds. start_s and end_s are seconds from the start of the ${fromPart ? "attached audio" : "whole recording"}.`,
        "If there is no speech in this part, return no segments.",
      ],
      format: "JSON segments: start_s, end_s, slide_no (null), text, lang ('ar', 'en' or 'mixed'). Return JSON only.",
    }),
  }], SEGMENTS_SCHEMA, TEMPERATURE.transcript, transcriptLimits(end - start));
  const segments = ((out.segments as Segment[]) ?? []).filter((s) => s.text?.trim());
  const seconds = (value: unknown) => (value == null ? NaN : Number(value));
  const shift = timeShift(segments.map((s) => ({ start: seconds(s.start_s), end: seconds(s.end_s) })), start, end);
  return segments.map((s, i) => {
    let a = seconds(s.start_s) + shift;
    let b = seconds(s.end_s) + shift;
    if (!Number.isFinite(a)) a = start + i * 30;
    if (!Number.isFinite(b) || b < a) b = a + 30;
    return { ...s, start_s: Math.round(a * 10) / 10, end_s: Math.round(b * 10) / 10, slide_no: null };
  });
}

/**
 * Output and time limits for transcribing `seconds` of audio. Speech is a few
 * tokens a second; the cap stops a model that loops on one phrase, and short
 * voice notes get a short timeout so all models can be tried within one run.
 */
function transcriptLimits(seconds: number): GeminiLimits {
  return {
    maxTokens: Math.min(32768, Math.max(4096, Math.ceil(seconds * 30))),
    timeoutMs: seconds <= 120 ? 35_000 : GEMINI_TIMEOUT_MS,
  };
}

function clock(s: number): string {
  const m = Math.floor(s / 60);
  return `${String(m).padStart(2, "0")}:${String(Math.floor(s % 60)).padStart(2, "0")}`;
}

async function replaceChunks(work: Work, segments: Segment[], id: (i: number) => string, prefix?: string): Promise<void> {
  const lectureId = work.lecture.lecture_id;
  const spoken = work.lecture.source_type === "audio";
  const rows = segments.map((s, i) => ({
    chunk_id: id(i),
    course_id: work.lecture.course_id,
    lecture_id: lectureId,
    text: s.text.trim(),
    slide_no: spoken ? null : (s.slide_no ?? i + 1),
    lang: ["ar", "en", "mixed"].includes(s.lang) ? s.lang : "mixed",
    topic_id: null,
    topic_confidence: null,
    start_s: spoken ? s.start_s : null,
    end_s: spoken ? s.end_s : null,
  }));
  const del = db.from("lecture_chunks").delete().eq("lecture_id", lectureId);
  must(await (prefix ? del.like("chunk_id", `${prefix}%`) : del));
  if (rows.length) must(await db.from("lecture_chunks").insert(rows));
}

const SEGMENTS_SCHEMA = {
  type: "object",
  properties: {
    segments: {
      type: "array",
      items: {
        type: "object",
        properties: {
          start_s: { type: "number", nullable: true },
          end_s: { type: "number", nullable: true },
          slide_no: { type: "integer", nullable: true },
          text: { type: "string" },
          lang: { type: "string", enum: ["ar", "en", "mixed"] },
        },
        required: ["text", "lang"],
      },
    },
  },
  required: ["segments"],
};

/** Slide text from a .pptx (a zip of slide XML files), one segment per slide. */
function pptxSegments(bytes: Uint8Array): Segment[] {
  const files = unzipSync(bytes, { filter: (f) => /^ppt\/slides\/slide\d+\.xml$/.test(f.name) });
  const decode = (s: string) => s.replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, '"')
    .replace(/&apos;/g, "'").replace(/&amp;/g, "&");
  return Object.keys(files)
    .map((name) => ({ n: Number(name.match(/slide(\d+)\.xml$/)![1]), xml: new TextDecoder().decode(files[name]) }))
    .sort((a, b) => a.n - b.n)
    .map(({ n, xml }) => {
      const lines = xml.split("</a:p>").map((p) => [...p.matchAll(/<a:t>([^<]*)<\/a:t>/g)].map((m) => decode(m[1])).join(""))
        .map((l) => l.trim()).filter(Boolean);
      const text = lines.join("\n");
      return { start_s: null, end_s: null, slide_no: n, text, lang: /[\u0600-\u06FF]/.test(text) ? (/[a-z]/i.test(text) ? "mixed" : "ar") : "en" };
    });
}

/** Duration in seconds from an MP4/M4A (mvhd box) or WAV header, or null. */
function audioDuration(b: Uint8Array): number | null {
  const v = new DataView(b.buffer, b.byteOffset, b.byteLength);
  const tag = (o: number) => String.fromCharCode(b[o], b[o + 1], b[o + 2], b[o + 3]);
  if (b.length > 44 && tag(0) === "RIFF" && tag(8) === "WAVE") {
    const byteRate = v.getUint32(28, true);
    return byteRate ? (b.length - 44) / byteRate : null;
  }
  const limit = Math.min(b.length - 32, 64_000_000);
  for (let i = 4; i < limit; i++) {
    if (b[i] === 0x6d && tag(i) === "mvhd") {
      const version = b[i + 4];
      const scale = version === 1 ? v.getUint32(i + 24) : v.getUint32(i + 16);
      const dur = version === 1 ? Number(v.getBigUint64(i + 28)) : v.getUint32(i + 20);
      return scale ? dur / scale : null;
    }
  }
  return null;
}

async function geminiDuration(file: Json): Promise<number | null> {
  try {
    const out = await gemini([file, {
      text: buildPrompt({
        role: "You measure audio recordings.",
        task: "How long is this recording?",
        format: 'Return JSON {"seconds": number}.',
      }),
    }], { type: "object", properties: { seconds: { type: "number" } }, required: ["seconds"] }, TEMPERATURE.recording_length);
    const s = Number(out.seconds);
    return Number.isFinite(s) && s > 0 ? s : null;
  } catch {
    return null;
  }
}

// --- stage 2: topics

async function lectureChunks(lectureId: number): Promise<Json[]> {
  return must(
    await db.from("lecture_chunks").select("chunk_id,text,topic_id").eq("lecture_id", lectureId).order("chunk_id"),
  ) as Json[];
}

function excerptList(chunks: Json[], maxChars = 200_000): string {
  let out = "";
  for (const [i, c] of chunks.entries()) {
    const line = `[${i}] ${String(c.text).replace(/\s+/g, " ").slice(0, 1500)}\n`;
    if (out.length + line.length > maxChars) break;
    out += line;
  }
  return out;
}

async function tagTopics(work: Work): Promise<void> {
  const chunks = await lectureChunks(work.lecture.lecture_id);
  if (!chunks.length) throw new Error("No excerpts to tag");
  const topicList = work.topics.map((t) => `${t.topic_id}: ${t.name}`).join("\n");
  const out = await gemini([{
    text: buildPrompt({
      role: "You tag university lecture excerpts with the course syllabus topic they teach.",
      task: `Excerpts of the university lecture "${work.lecture.title}" are in the context, numbered [i]. Tag each excerpt with the topic_id of the syllabus topic it teaches, or null if none fits (title slides, admin, small talk).`,
      rules: [
        "Give every excerpt an entry with i, topic_id and confidence.",
        "Pick the closest topic whenever the excerpt teaches course material.",
      ],
      context: ["Syllabus:", topicList, "", "Excerpts:", excerptList(chunks)],
      format: 'Return JSON {"tags": [{"i": number, "topic_id": number|null, "confidence": number 0-1}]} with one entry per excerpt.',
    }),
  }], TAGS_SCHEMA, TEMPERATURE.topic_tags);
  const known = new Set(work.topics.map((t) => t.topic_id as number));
  const tags = new Map<number, { topic: number | null; conf: number }>();
  for (const tag of (out.tags as Json[]) ?? []) {
    const i = Number(tag.i);
    const topic = tag.topic_id == null ? null : Number(tag.topic_id);
    if (Number.isInteger(i) && i >= 0 && i < chunks.length) {
      tags.set(i, { topic: topic != null && known.has(topic) ? topic : null, conf: Math.min(1, Math.max(0, Number(tag.confidence) || 0.7)) });
    }
  }
  if (!tags.size) throw new Error("No topic tags returned");
  // Every excerpt untagged is almost always a bad answer; ask once more before accepting it.
  const untagged = [...tags.values()].every((t) => t.topic == null);
  if (untagged && chunks.length > 1 && !work.job.payload.stage_errors) throw new Error("No excerpt matched a topic");
  await saveTags(work, chunks, (i) => tags.get(i) ?? { topic: null, conf: 0 });
  await setStage(work, "summary");
}

async function saveTags(work: Work, chunks: Json[], tagOf: (i: number) => { topic: number | null; conf: number }): Promise<void> {
  const groups = new Map<string, string[]>();
  chunks.forEach((c, i) => {
    const t = tagOf(i);
    const key = t.topic == null ? "null" : `${t.topic}|${Math.round(t.conf * 100) / 100}`;
    groups.set(key, [...(groups.get(key) ?? []), c.chunk_id as string]);
  });
  for (const [key, ids] of groups) {
    const [topic, conf] = key === "null" ? [null, null] : key.split("|").map(Number);
    must(await db.from("lecture_chunks").update({ topic_id: topic, topic_confidence: conf }).in("chunk_id", ids));
  }
}

const TAGS_SCHEMA = {
  type: "object",
  properties: {
    tags: {
      type: "array",
      items: {
        type: "object",
        properties: { i: { type: "integer" }, topic_id: { type: "integer", nullable: true }, confidence: { type: "number" } },
        required: ["i", "topic_id", "confidence"],
      },
    },
  },
  required: ["tags"],
};

// --- flashcards: written with the summary (stage 3), or on request for a lecture
// processed before cards existed. Like the summary, a card only says what an excerpt
// says: a card that names no real excerpt is dropped.

const FLASHCARD_RULES = [
  `flashcards: up to ${FLASHCARDS_PER_LECTURE} study cards on what the excerpts actually teach (fewer, or none, if they teach little).`,
  "front: a short question or key term (under 150 characters). back: its answer in one or two sentences (under 300 characters).",
  "Write cards in the lecture's main language and keep English technical terms as the lecturer says them.",
  "Each card has the index i of the excerpt its answer comes from and the topic_id it tests. Don't repeat a summary point word for word.",
];

const CARD_ITEM_SCHEMA = {
  type: "object",
  properties: {
    front: { type: "string" },
    back: { type: "string" },
    i: { type: "integer" },
    topic_id: { type: "integer", nullable: true },
  },
  required: ["front", "back", "i"],
};

const CARDS_SCHEMA = {
  type: "object",
  properties: { flashcards: { type: "array", items: CARD_ITEM_SCHEMA } },
  required: ["flashcards"],
};

function cardText(value: unknown, max: number): string {
  return String(value ?? "").replace(/\s+/g, " ").trim().slice(0, max);
}

/** Gemini's cards as `flashcards` rows: tied to a real excerpt, trimmed, without repeats. */
function cardRows(lecture: Lecture, chunks: Json[], cards: Json[], topics: Json[]): Json[] {
  const known = new Set(topics.map((t) => t.topic_id as number));
  const seen = new Set<string>();
  const rows: Json[] = [];
  for (const card of cards) {
    const front = cardText(card.front, CARD_FRONT_CHARS);
    const back = cardText(card.back, CARD_BACK_CHARS);
    const i = Number(card.i);
    if (!front || !back || !Number.isInteger(i) || i < 0 || i >= chunks.length) continue;
    const key = front.toLowerCase();
    if (seen.has(key)) continue;
    seen.add(key);
    const chunk = chunks[i];
    const topic = card.topic_id == null ? null : Number(card.topic_id);
    rows.push({
      course_id: lecture.course_id, lecture_id: lecture.lecture_id, position: rows.length + 1, front, back,
      chunk_id: chunk.chunk_id, topic_id: topic != null && known.has(topic) ? topic : (chunk.topic_id ?? null),
    });
    if (rows.length >= FLASHCARDS_PER_LECTURE) break;
  }
  return rows;
}

/** Replaces the lecture's cards; a re-processed lecture gets a fresh deck. */
async function saveFlashcards(lecture: Lecture, rows: Json[]): Promise<void> {
  must(await db.from("flashcards").delete().eq("lecture_id", lecture.lecture_id));
  if (rows.length) must(await db.from("flashcards").insert(rows));
}

/** Cards are a bonus on top of the summary and quiz: a failure is logged, never fails the job. */
async function saveFlashcardsSafely(lecture: Lecture, rows: Json[]): Promise<void> {
  try {
    await saveFlashcards(lecture, rows);
  } catch (error) {
    console.error(`flashcards for lecture ${lecture.lecture_id} not saved:`, error);
  }
}

/** The lecture's cards in order, with the time or slide of the excerpt each comes from. */
async function lectureFlashcards(lectureId: number): Promise<Json[]> {
  const cards = must(
    await db.from("flashcards").select("card_id,position,front,back,chunk_id,topic_id").eq("lecture_id", lectureId)
      .order("position"),
  ) as Json[];
  const ids = [...new Set(cards.map((c) => c.chunk_id).filter((id): id is string => typeof id === "string"))];
  const sources = ids.length
    ? must(await db.from("lecture_chunks").select("chunk_id,start_s,slide_no").in("chunk_id", ids)) as Json[]
    : [];
  const where = new Map(sources.map((s) => [s.chunk_id as string, s]));
  return cards.map((c) => {
    const source = where.get(c.chunk_id as string);
    return { ...c, start_s: source?.start_s ?? null, slide_no: source?.slide_no ?? null };
  });
}

/** `POST /lectures/{id}/flashcards`: the lecture's cards, made now if it has none yet. */
async function makeFlashcards(row: Json): Promise<Json[]> {
  const lecture = row as unknown as Lecture;
  const existing = await lectureFlashcards(lecture.lecture_id);
  if (existing.length) return existing;
  if (row.status !== "done") throw new HttpError(409, "Lecture is still processing");
  const chunks = await lectureChunks(lecture.lecture_id);
  if (!chunks.length) return [];
  const topics = (await courseTopics(lecture.course_id)).filter((t) => String(t.name).toLowerCase() !== "other");
  const uid = llmContext.getStore()?.userId;
  const ref = `flashcards:${lecture.lecture_id}:${crypto.randomUUID()}`;
  if (uid) await fairUse.charge(uid, [{ metric: "quiz_generations", amount: 1 }], ref);
  let out: Json;
  try {
    out = await gemini([{
      text: buildPrompt({
        role: "You write study flashcards for an Egyptian university student.",
        task: `Write flashcards for the university lecture "${lecture.title}" from its excerpts in the context, numbered [i].`,
        rules: [GROUNDING_RULE, ...FLASHCARD_RULES],
        context: ["Topics, one of:", topics.map((t) => `${t.topic_id}: ${t.name}`).join("\n"), "", "Excerpts:", excerptList(chunks, 120_000)],
        format: "JSON flashcards: front, back, i, topic_id. Return JSON only.",
      }),
    }], CARDS_SCHEMA, TEMPERATURE.flashcards);
  } catch (error) {
    console.error(`flashcards for lecture ${lecture.lecture_id}:`, error);
    if (uid) await fairUse.release(uid, ref);
    throw new HttpError(502, "Could not make flashcards right now");
  }
  const rows = cardRows(lecture, chunks, (out.flashcards as Json[]) ?? [], topics);
  // Two requests at once: the second insert hits unique (lecture_id, position); keep the first deck.
  if (rows.length && !(await lectureFlashcards(lecture.lecture_id)).length) {
    const { error } = await db.from("flashcards").insert(rows);
    if (error) console.error(`flashcards for lecture ${lecture.lecture_id} not saved:`, error.message);
  }
  return await lectureFlashcards(lecture.lecture_id);
}

// --- stage 3: summary, quiz and flashcards

/**
 * Three steps, so each fits one invocation and each has its own temperature
 * (prompts/catalog.json): the study points and flashcards (cold), then the
 * drafted questions (warmer, with few-shot examples; kept in the job payload),
 * then the answer-key check and saving the questions that passed it.
 */
async function writeSummary(work: Work): Promise<void> {
  const chunks = await lectureChunks(work.lecture.lecture_id);
  if (!chunks.length) throw new Error("No excerpts to summarise");
  const drafts = work.job.payload.quiz_drafts as QuizDraft[] | undefined;
  if (!drafts && !work.job.payload.summary_written) return await draftSummary(work, chunks);
  if (!drafts) return await draftQuiz(work, chunks);
  const result = await checkAnswerKeys(drafts, answerSampler(chunks), ANSWER_CHECK);
  if (drafts.length && ANSWER_CHECK.samples > 0 && !result.samplesAnswered) {
    console.warn(`lecture ${work.lecture.lecture_id}: answer check could not run; questions saved unchecked`);
  } else if (result.dropped) {
    console.log(`lecture ${work.lecture.lecture_id}: answer check dropped ${result.dropped} of ${drafts.length} questions`);
  }
  await saveQuestions(work, result.kept.slice(0, QUESTIONS_PER_LECTURE));
  await savePayload(work, { quiz_drafts: null, answer_check: { drafted: drafts.length, dropped: result.dropped, samples: result.samplesAnswered } });
  await finishJob(work, null);
}

function topicLines(work: Work): string {
  return work.topics.filter((t) => String(t.name).toLowerCase() !== "other").map((t) => `${t.topic_id}: ${t.name}`).join("\n");
}

/** Step 1: study points and flashcards, at the cold summary temperature. */
async function draftSummary(work: Work, chunks: Json[]): Promise<void> {
  const out = await gemini([{
    text: buildPrompt({
      role: "You write study material for an Egyptian university student from their own lecture.",
      task: `Summarise the university lecture "${work.lecture.title}" and write flashcards, from its excerpts in the context, numbered [i].`,
      rules: [
        GROUNDING_RULE,
        "A short recording gets a short summary.",
        "summary: 1 to 4 short study points (each under 200 characters) in the lecture's main language, each with the index i of the excerpt it comes from.",
        ...FLASHCARD_RULES,
      ],
      context: ["Topics, one of:", topicLines(work), "", "Excerpts:", excerptList(chunks, 120_000)],
      format: "JSON with summary (text, i) and flashcards (front, back, i, topic_id). Return JSON only.",
    }),
  }], SUMMARY_SCHEMA, TEMPERATURE.summary);
  const points = ((out.summary as Json[]) ?? []).filter((p) => String(p.text ?? "").trim()).slice(0, 4).map((p) => ({
    chunk_id: chunks[Math.min(Math.max(0, Number(p.i) || 0), chunks.length - 1)].chunk_id,
    text: String(p.text).trim(),
  }));
  if (!points.length) throw new Error("No summary returned");
  await saveSummary(work, points);
  await saveFlashcardsSafely(work.lecture, cardRows(work.lecture, chunks, (out.flashcards as Json[]) ?? [], work.topics));
  await savePayload(work, { summary_written: true });
}

/** Step 2: drafted questions, kept in the job payload for the answer-key check. */
async function draftQuiz(work: Work, chunks: Json[]): Promise<void> {
  const out = await gemini([{
    text: quizPrompt(work.lecture.title, topicLines(work), excerptList(chunks, 120_000), QUESTIONS_PER_LECTURE + DRAFT_EXTRA),
  }], QUIZ_SCHEMA, TEMPERATURE.quiz);
  await savePayload(work, { quiz_drafts: validDrafts(work, (out.questions as Json[]) ?? [], chunks) });
}

/** Well-formed drafts only, with a known topic_id, at most 10, each with its hint, explanation and source excerpt. */
function validDrafts(work: Work, questions: Json[], chunks: Json[]): QuizDraft[] {
  const known = new Set(work.topics.map((t) => t.topic_id as number));
  const defaultTopic = (work.topics.find((t) => String(t.name).toLowerCase() !== "other") ?? work.topics[0])?.topic_id as number;
  return questions
    .filter((q) => String(q.stem ?? "").trim() && Array.isArray(q.choices) && (q.choices as unknown[]).length >= 2 &&
      Number.isInteger(q.answer_index) && (q.answer_index as number) >= 0 && (q.answer_index as number) < (q.choices as unknown[]).length)
    .slice(0, 10)
    .map((q) => ({
      topic_id: known.has(Number(q.topic_id)) ? Number(q.topic_id) : defaultTopic,
      stem: String(q.stem).trim(), choices: (q.choices as unknown[]).map(String), answer_index: q.answer_index as number,
      ...draftFeedback(q, chunks),
    }));
}

async function saveSummary(work: Work, points: Json[]): Promise<void> {
  must(await db.from("lecture_summaries").upsert({ lecture_id: work.lecture.lecture_id, points, updated_at: now() }));
}

async function saveQuestions(work: Work, questions: QuizDraft[]): Promise<void> {
  const lectureId = work.lecture.lecture_id;
  const rows = questions.map((q) => ({
    course_id: work.lecture.course_id, lecture_id: lectureId, topic_id: q.topic_id,
    stem: q.stem, choices: q.choices, answer_index: q.answer_index, answer_agreement: q.answer_agreement ?? null,
    hint: q.hint ?? null, explanation: q.explanation ?? null, chunk_id: q.chunk_id ?? null,
  }));
  if (!rows.length) return;
  // A resumed job may have saved questions already; keep any that students answered.
  await db.from("quiz_questions").delete().eq("lecture_id", lectureId);
  const existing = must(await db.from("quiz_questions").select("question_id").eq("lecture_id", lectureId).limit(1)) as Json[];
  if (existing.length) return;
  const saved = await db.from("quiz_questions").insert(rows);
  if (!saved.error) return;
  // Before migration 0018 the table has no hint, explanation or chunk_id: keep the quiz without them.
  console.warn(`lecture ${lectureId}: questions saved without feedback (${saved.error.message})`);
  must(await db.from("quiz_questions").insert(rows.map(({ hint: _h, explanation: _e, chunk_id: _c, ...rest }) => rest)));
}

const ANSWER_SCHEMA = {
  type: "object",
  properties: {
    answers: {
      type: "array",
      items: { type: "object", properties: { q: { type: "integer" }, answer_index: { type: "integer" } }, required: ["q", "answer_index"] },
    },
  },
  required: ["answers"],
};

/** Asks Gemini to answer the drafted questions from the excerpts alone, without the key. */
function answerSampler(chunks: Json[]): AnswerSampler {
  const excerpts = excerptList(chunks, 120_000);
  return async (questions) => {
    const listed = questions.map((q, n) =>
      [`Q${n}: ${q.stem}`, ...q.choices.map((c, i) => `  ${i}) ${c}`)].join("\n")
    ).join("\n\n");
    const ask = gemini([{
      text: buildPrompt({
        role: "You are a careful student taking a quiz on one lecture.",
        task: "Answer each multiple-choice question in the context using only the lecture excerpts that follow the questions.",
        rules: ["Work out each answer on its own; pick exactly one choice per question."],
        context: ["Questions:", listed, "", "Excerpts:", excerpts],
        format: "JSON answers: one entry per question, q = the question number, answer_index = the 0-based number of the choice. Return JSON only.",
      }),
    }], ANSWER_SCHEMA, ANSWER_CHECK.temperature, { maxTokens: 2048, timeoutMs: ANSWER_CHECK_DEADLINE_MS });
    const out = await withDeadline(ask, ANSWER_CHECK_DEADLINE_MS);
    const picks: (number | null)[] = questions.map(() => null);
    for (const a of (out.answers as Json[]) ?? []) {
      const q = Number(a.q);
      if (Number.isInteger(q) && q >= 0 && q < picks.length && picks[q] === null) picks[q] = Number(a.answer_index);
    }
    return picks;
  };
}

function withDeadline<T>(promise: Promise<T>, ms: number): Promise<T> {
  let timer: ReturnType<typeof setTimeout> | undefined;
  const late = new Promise<never>((_, reject) => {
    timer = setTimeout(() => reject(new Error(`no answer within ${ms} ms`)), ms);
  });
  return Promise.race([promise, late]).finally(() => clearTimeout(timer));
}

const SUMMARY_SCHEMA = {
  type: "object",
  properties: {
    summary: {
      type: "array",
      items: { type: "object", properties: { text: { type: "string" }, i: { type: "integer" } }, required: ["text"] },
    },
    flashcards: { type: "array", items: CARD_ITEM_SCHEMA },
  },
  required: ["summary", "flashcards"],
};

const QUIZ_SCHEMA = {
  type: "object",
  properties: {
    questions: {
      type: "array",
      items: {
        type: "object",
        properties: {
          topic_id: { type: "integer" },
          stem: { type: "string" },
          choices: { type: "array", items: { type: "string" } },
          answer_index: { type: "integer" },
          ...FEEDBACK_SCHEMA_PROPERTIES,
        },
        required: ["topic_id", "stem", "choices", "answer_index"],
      },
    },
  },
  required: ["questions"],
};

async function finishJob(work: Work, fallback: string | null): Promise<void> {
  const fallbacks = [...((work.job.payload.fallbacks as string[]) ?? []), ...(fallback ? [fallback] : [])];
  await setStage(work, "done", { lease: null, fallbacks });
  await db.from("lectures").update({ status: "done" }).eq("lecture_id", work.lecture.lecture_id);
  await db.from("jobs").update({
    status: "done", updated_at: now(),
    error: fallbacks.length ? `fallback: ${fallbacks.join(", ")}: ${work.job.payload.last_error ?? ""}`.slice(0, 500) : null,
  }).eq("job_id", work.job.job_id);
}

// --- fallbacks: used only after a stage failed twice, and reported to the app.
// They never invent lecture content: a summary is built from what was really
// read or heard, and a lecture with nothing readable fails with a clear message.

async function fallbackStage(work: Work, stage: string): Promise<void> {
  const chunks = await lectureChunks(work.lecture.lecture_id);
  if (!chunks.length) return await failLecture(work, stage);
  if (stage === "reading" || stage === "queued") {
    await savePayload(work, { fallbacks: [...((work.job.payload.fallbacks as string[]) ?? []), "reading (partial)"] });
    return await setStage(work, "topics");
  }
  if (stage === "topics") {
    await saveTags(work, chunks, (i) => ({ topic: keywordTopic(String(chunks[i].text), work.topics), conf: 0.3 }));
    await savePayload(work, { fallbacks: [...((work.job.payload.fallbacks as string[]) ?? []), "topics"] });
    return await setStage(work, "summary");
  }
  // The study points may already be saved (step 1) when only the quiz failed; keep them.
  if (!work.job.payload.summary_written) await saveExcerptSummary(work, chunks);
  await finishJob(work, work.job.payload.summary_written ? "quiz" : "summary");
}

/** The job ran out of time: keep what was really read, or fail if nothing was. */
async function finishWithFallback(work: Work, reason: string): Promise<void> {
  const chunks = await lectureChunks(work.lecture.lecture_id);
  if (!chunks.length) return await failLecture(work, reason);
  await saveExcerptSummary(work, chunks);
  await finishJob(work, reason);
}

/** Study points quoted from the lecture's own first excerpts; no quiz, since none was written. */
async function saveExcerptSummary(work: Work, chunks: Json[]): Promise<void> {
  const points = chunks.slice(0, 3).map((c) => ({ chunk_id: c.chunk_id, text: String(c.text).slice(0, 200) }));
  await saveSummary(work, points);
}

/** Nothing could be read or heard: the app shows "Processing failed" instead of made-up content. */
async function failLecture(work: Work, stage: string): Promise<void> {
  const reason = `${stage}: ${work.job.payload.last_error ?? "nothing readable"}`.slice(0, 500);
  await setStage(work, "failed", { lease: null });
  await db.from("lectures").update({ status: "failed" }).eq("lecture_id", work.lecture.lecture_id);
  await db.from("jobs").update({ status: "failed", updated_at: now(), error: reason }).eq("job_id", work.job.job_id);
}

function keywordTopic(text: string, topics: Json[]): number | null {
  const lower = text.toLowerCase();
  let best: number | null = null;
  let score = 0;
  for (const t of topics) {
    const words = String(t.name).toLowerCase().split(/\W+/).filter((w) => w.length > 3);
    const hits = words.filter((w) => lower.includes(w)).length;
    if (hits > score) { score = hits; best = t.topic_id as number; }
  }
  return best;
}

// --- playback

const AUDIO_LINK_SECONDS = 3600;

/** A private, expiring link to a recorded lecture's own file, for the app's player. */
async function lectureAudio(lecture: Json): Promise<Json> {
  if (lecture.source_type !== "audio") throw new HttpError(404, "This lecture has no recording");
  const path = lecture.storage_path as string;
  const { data, error } = await db.storage.from(BUCKET).createSignedUrl(path, AUDIO_LINK_SECONDS);
  if (error || !data?.signedUrl) {
    console.error("audio link failed", error);
    throw new HttpError(503, "Backend temporarily unavailable");
  }
  const extension = path.split(".").pop() ?? "";
  return {
    lecture_id: lecture.lecture_id,
    url: data.signedUrl,
    content_type: MEDIA_BY_EXTENSION[extension] ?? "audio/mp4",
    expires_in: AUDIO_LINK_SECONDS,
  };
}

// --- status for the app

/** Adds the job's live stage to a lecture row, and resumes a job whose worker stopped. */
async function withProgress(row: Json, auth: string): Promise<Json> {
  let job = await latestJob(row.lecture_id as number);
  if (job?.payload?.path === "worker" && job.status === "failed") {
    // The worker gave up on this lecture: process it here instead of showing "failed".
    const reason = `worker failed: ${job.error ?? "no error saved"}`.slice(0, 200);
    if (await switchToGemini(job, reason)) {
      // @ts-ignore EdgeRuntime is provided by Supabase Edge Functions.
      EdgeRuntime.waitUntil(runJob(row.lecture_id as number, auth));
      job = await latestJob(row.lecture_id as number);
      row = { ...row, status: "processing" };
    }
  } else if (job?.payload?.path === "worker" && job.status !== "done") {
    // @ts-ignore EdgeRuntime is provided by Supabase Edge Functions.
    EdgeRuntime.waitUntil(watchWorkerJob(job, auth));
  }
  const p = job?.payload ?? {};
  let stage = (p.stage as string) ?? (row.status === "done" ? "done" : "queued");
  if (row.status === "done") stage = "done";
  if (row.status === "failed") stage = "failed";
  if (job && stage !== "done" && stage !== "failed" && isStalled(job)) {
    // @ts-ignore EdgeRuntime is provided by Supabase Edge Functions.
    EdgeRuntime.waitUntil(runJob(row.lecture_id as number, auth));
  }
  const index = Math.max(0, STAGES.indexOf(stage));
  let stageProgress = 0;
  if (stage === "reading" && Number(p.duration_s) > 0) stageProgress = Math.min(1, Number(p.next_s ?? 0) / Number(p.duration_s));
  const fallbacks = (p.fallbacks as string[]) ?? [];
  return {
    ...row,
    stage,
    stage_progress: Math.round(stageProgress * 100) / 100,
    progress: stage === "done" ? 1 : Math.round(((index + stageProgress) / (STAGES.length - 1)) * 100) / 100,
    duration_s: p.duration_s ?? null,
    stage_started_at: p.stage_at ?? null,
    is_fallback: fallbacks.length > 0,
    fallback_parts: fallbacks,
    processed_by: (p.path as string | undefined) ?? "gemini",
    models: p.path === "worker" ? (p.models ?? null) : null,
  };
}

// ------------------------------------------------------------------ python worker

/** Right after upload: wake the worker for this lecture, or process it here if the worker is down. */
async function handToWorker(lectureId: number, auth: string): Promise<void> {
  const health = await workerHealth(true);
  const answer = health.ok ? await workerRun((await latestJob(lectureId))!.job_id, WORKER_HEALTH_MS) : null;
  if (answer && answer.status < 300) {
    console.log(`lecture ${lectureId}: worker path (Models B and C)`, health.models ?? "");
    return;
  }
  const job = await latestJob(lectureId);
  if (!job || job.status !== "pending") return; // the worker's poll loop took it anyway
  const reason = health.ok ? `worker answered ${answer?.status ?? "nothing"}` : `worker unreachable (${health.reason})`;
  if (await switchToGemini(job, reason)) await runJob(lectureId, auth);
}

/** On status polls: re-wake a worker job that has waited a while, or take it over if the worker is gone. */
async function watchWorkerJob(job: Job, auth: string): Promise<void> {
  if (Date.now() - Date.parse(job.updated_at) < WORKER_STALL_MS) return;
  const health = await workerHealth(true);
  if (!health.ok) {
    if (await switchToGemini(job, `worker unreachable (${health.reason})`)) await runJob(job.lecture_id, auth);
    return;
  }
  // A running job with no heartbeat lost its worker (restart or crash): put it back in the worker's queue.
  const { data } = await db.from("jobs").update({ status: "pending", updated_at: now() })
    .eq("job_id", job.job_id).eq("updated_at", job.updated_at).select("job_id");
  if (data?.length) await workerRun(job.job_id, WORKER_HEALTH_MS);
}

/** "Try again" on a failed lecture: the same file goes through every stage again (lecture_retry.ts). */
async function retryLecture(uid: string, lectureId: number, auth: string): Promise<Response> {
  const lecture = await visibleLecture(uid, lectureId);
  const job = await latestJob(lectureId);
  const decision = retryDecision(String(lecture.status ?? ""), job?.payload);
  if (!decision.ok) {
    const detail = decision.reason === "retry_limit"
      ? "This lecture was tried too many times; upload a clearer file"
      : "Only a lecture whose processing failed can be tried again";
    return json({ detail, reason: decision.reason }, decision.status);
  }
  if (!job) throw new HttpError(409, "This lecture has no processing job");
  const route = workerConfigured() ? "worker" : "gemini";
  const { data } = await db.from("jobs").update(retryJobUpdate(job.payload, route, decision.retries, now()))
    .eq("job_id", job.job_id).eq("updated_at", job.updated_at).select("job_id");
  // Someone else's retry won the race: theirs is already running, so this one only reports it.
  if (data?.length) {
    await db.from("lectures").update({ status: "processing" }).eq("lecture_id", lectureId);
    // @ts-ignore EdgeRuntime is provided by Supabase Edge Functions.
    EdgeRuntime.waitUntil(route === "worker" ? handToWorker(lectureId, auth) : runJob(lectureId, auth));
  }
  return json(retryResponse(lectureId, decision.retries), 202);
}

/** Moves a worker job to this function's Gemini processing. Status "running" keeps the worker's poll loop off it. */
async function switchToGemini(job: Job, reason: string): Promise<boolean> {
  const payload = {
    ...(job.payload ?? {}), path: "gemini", path_reason: reason, gemini_at: now(),
    lease: null, stage: "queued", stage_at: now(), stage_errors: 0,
  };
  const { data } = await db.from("jobs").update({ payload, status: "running", error: null, updated_at: now() })
    .eq("job_id", job.job_id).eq("updated_at", job.updated_at).select("job_id");
  if (!data?.length) return false;
  console.warn(`lecture ${job.lecture_id}: Gemini path (${reason})`);
  await db.from("lectures").update({ status: "processing" }).eq("lecture_id", job.lecture_id);
  return true;
}

// ------------------------------------------------------------------ gemini

async function geminiFilePart(media: string, bytes: Uint8Array, forceFile: boolean): Promise<Json> {
  const mime = media === "audio/x-m4a" || media === "audio/m4a" ? "audio/mp4" : media;
  if (!forceFile && bytes.length <= INLINE_LIMIT) {
    return { inline_data: { mime_type: mime, data: base64(bytes) } };
  }
  const start = await fetch(`https://generativelanguage.googleapis.com/upload/v1beta/files?key=${GEMINI_KEY}`, {
    method: "POST",
    headers: {
      "X-Goog-Upload-Protocol": "resumable",
      "X-Goog-Upload-Command": "start",
      "X-Goog-Upload-Header-Content-Length": String(bytes.length),
      "X-Goog-Upload-Header-Content-Type": mime,
      "Content-Type": "application/json",
    },
    body: JSON.stringify({ file: { display_name: "lecture" } }),
  });
  const uploadUrl = start.headers.get("x-goog-upload-url");
  if (!uploadUrl) throw new Error(`Gemini upload start failed: ${start.status}`);
  const done = await fetch(uploadUrl, {
    method: "POST",
    headers: { "X-Goog-Upload-Command": "upload, finalize", "X-Goog-Upload-Offset": "0" },
    body: new Blob([bytes as BlobPart]),
  });
  let file = (await done.json()).file as Json;
  for (let i = 0; i < 40 && file?.state === "PROCESSING"; i++) {
    await new Promise((r) => setTimeout(r, 3000));
    file = await (await fetch(`https://generativelanguage.googleapis.com/v1beta/${file.name}?key=${GEMINI_KEY}`)).json();
  }
  if (file?.state !== "ACTIVE") throw new Error(`Gemini file not ready: ${file?.state}`);
  return { file_data: { mime_type: mime, file_uri: file.uri } };
}

function base64(bytes: Uint8Array): string {
  let binary = "";
  for (let i = 0; i < bytes.length; i += 0x8000) {
    binary += String.fromCharCode(...bytes.subarray(i, i + 0x8000));
  }
  return btoa(binary);
}

type GeminiLimits = { maxTokens?: number; timeoutMs?: number };

/**
 * Asks each model in GEMINI_MODELS in turn. A model that errors, times out or
 * returns cut-off JSON (often a transcript stuck repeating itself) is skipped
 * for the next one, so one slow model can't sink the whole lecture.
 */
async function gemini(parts: Json[], schema: Json | undefined, temperature: number, limits: GeminiLimits = {}): Promise<Json> {
  if (!GEMINI_KEY) throw new Error("GEMINI_API_KEY is not set");
  const errors: string[] = [];
  for (const model of GEMINI_MODELS) {
    try {
      const response = await fetch(
        `https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent?key=${GEMINI_KEY}`,
        {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          signal: AbortSignal.timeout(limits.timeoutMs ?? GEMINI_TIMEOUT_MS),
          body: JSON.stringify({
            contents: [{ role: "user", parts }],
            generationConfig: {
              responseMimeType: "application/json",
              maxOutputTokens: limits.maxTokens ?? 32768,
              ...(schema ? { responseSchema: schema } : {}),
              temperature,
            },
          }),
        },
      );
      if (!response.ok) {
        errors.push(`${model}: ${response.status} ${(await response.text()).slice(0, 200)}`);
        if (response.status === 401 || response.status === 403) break; // bad key: no model will work
        continue;
      }
      const body = await response.json();
      await usageStore.recordLlmCall(llmCallRow(model, body, llmContext.getStore()));
      const text = body?.candidates?.[0]?.content?.parts?.map((p: Json) => p.text ?? "").join("") ?? "";
      return JSON.parse(text);
    } catch (error) {
      errors.push(`${model}: ${String(error).slice(0, 120)}`);
    }
  }
  throw new Error(`Gemini failed: ${errors.join("; ")}`);
}

// ------------------------------------------------------------------ chat

const CHAT_CONTEXT_CHARS = 200_000;
const CHAT_LECTURES = 80;
const CHAT_QUOTES = 3;
const QUOTE_CHARS = 400;
const CHAT_SCHEMA = {
  type: "OBJECT",
  properties: {
    answer: { type: "STRING" },
    is_grounded: { type: "BOOLEAN" },
    lecture_id: { type: "INTEGER", nullable: true },
    quotes: {
      type: "ARRAY",
      items: {
        type: "OBJECT",
        properties: { chunk_id: { type: "STRING" }, quote: { type: "STRING" } },
        required: ["chunk_id", "quote"],
      },
    },
  },
  required: ["answer", "is_grounded", "quotes"],
};

type ChatChunk = {
  chunk_id: string; lecture_id: number; text: string; start_s: number | null; end_s: number | null; slide_no: number | null;
};

/** Every excerpt of the given lectures, read page by page past PostgREST's row cap. */
async function allChunks(ids: number[]): Promise<ChatChunk[]> {
  const rows: ChatChunk[] = [];
  for (let from = 0; ids.length; from += 1000) {
    const page = must(
      await db.from("lecture_chunks").select("chunk_id,lecture_id,text,start_s,end_s,slide_no").in("lecture_id", ids)
        .order("lecture_id").order("chunk_id").range(from, from + 999),
    ) as ChatChunk[];
    rows.push(...page);
    if (page.length < 1000) break;
  }
  return rows;
}

/** Lectures in course order (the open course first), then excerpt order. */
function courseOrder(chunks: ChatChunk[], order: Map<number, number>): ChatChunk[] {
  return [...chunks].sort((a, b) => (order.get(a.lecture_id)! - order.get(b.lecture_id)!) || a.chunk_id.localeCompare(b.chunk_id));
}

const embedOptions = () => ({
  key: GEMINI_KEY, model: EMBED_MODEL, dims: EMBED_DIMS,
  onResponse: (body: Json) => usageStore.recordLlmCall(llmCallRow(EMBED_MODEL, body, llmContext.getStore())),
});

/**
 * Cached vectors for these excerpts (chunk_embeddings), embedding the missing ones.
 * Null when some are still missing, so this chat falls back to word overlap.
 */
async function chunkVectors(chunks: ChatChunk[]): Promise<Map<string, number[]> | null> {
  const vectors = new Map<string, number[]>();
  for (let i = 0; i < chunks.length; i += 200) {
    const ids = chunks.slice(i, i + 200).map((c) => c.chunk_id);
    const rows = must(
      await db.from("chunk_embeddings").select("chunk_id,embedding").eq("model", EMBED_MODEL).in("chunk_id", ids),
    ) as Json[];
    for (const r of rows) {
      if (Array.isArray(r.embedding) && r.embedding.length === EMBED_DIMS) vectors.set(String(r.chunk_id), r.embedding as number[]);
    }
  }
  const missing = chunks.filter((c) => !vectors.has(c.chunk_id));
  const now = missing.slice(0, EMBED_NEW_PER_CHAT);
  if (now.length) {
    const made = await embedTexts(now.map((c) => c.text), "RETRIEVAL_DOCUMENT", embedOptions());
    const rows = now.map((c, i) => ({ chunk_id: c.chunk_id, model: EMBED_MODEL, embedding: made[i], updated_at: new Date().toISOString() }));
    const { error } = await db.from("chunk_embeddings").upsert(rows);
    if (error) console.error("chunk embeddings not saved:", error.message);
    now.forEach((c, i) => vectors.set(c.chunk_id, made[i]));
  }
  return missing.length > now.length ? null : vectors;
}

/**
 * The excerpts the coach reads: the ones closest in meaning to the question
 * (embeddings), so Arabic, English and transliterated terms for the same idea
 * match. Word overlap is only the fallback when embeddings aren't available.
 */
async function pickExcerpts(chunks: ChatChunk[], order: Map<number, number>, query: string): Promise<{ excerpts: ChatChunk[]; byMeaning: boolean }> {
  const sorted = courseOrder(chunks, order);
  if (!sorted.length) return { excerpts: [], byMeaning: false };
  try {
    const vectors = await chunkVectors(sorted);
    if (vectors) {
      const [asked] = await embedTexts([query], "RETRIEVAL_QUERY", embedOptions());
      const picked = pickByMeaning(sorted, vectors, asked, { chars: Math.min(MEANING_CHARS, CHAT_CONTEXT_CHARS) });
      if (picked) return { excerpts: picked, byMeaning: true };
    }
  } catch (error) {
    console.warn("tutor retrieval by meaning failed; using word overlap:", String(error).slice(0, 200));
  }
  return { excerpts: pickByWords(sorted, query, CHAT_CONTEXT_CHARS), byMeaning: false };
}

function chunkLabel(c: ChatChunk): string {
  if (c.start_s != null) return `at ${clock(c.start_s)}`;
  return c.slide_no != null ? `slide ${c.slide_no}` : "";
}

/**
 * Answers a student's question from the course's own lectures (transcripts and
 * slides) when they cover it, with exact quotes the app can play back; falls back
 * to the model's own knowledge, flagged, when they don't.
 */
async function chat(uid: string, body: Json): Promise<Json> {
  const courseId = positiveInt(String(body.course_id ?? ""), "course_id");
  const message = String(body.message ?? "").trim().slice(0, 2000);
  if (!message) throw new HttpError(422, "message is required");
  await requireMember(uid, courseId);
  const course = (must(await db.from("courses").select("name,name_ar").eq("course_id", courseId).limit(1)) as Json[])[0] ?? {};
  const topics = await courseTopics(courseId);
  const lectures = await chatLectures(uid, courseId);
  const order = new Map(lectures.map((l, i) => [l.lecture_id as number, i]));
  const byId = new Map(lectures.map((l) => [l.lecture_id as number, l]));
  const pastTurns = Array.isArray(body.history) ? body.history as Json[] : [];
  const { excerpts, byMeaning } = await pickExcerpts(await allChunks([...order.keys()]), order, searchText(message, pastTurns));
  let context = "";
  let current = -1;
  for (const c of excerpts) {
    if (c.lecture_id !== current) {
      current = c.lecture_id;
      const l = byId.get(current)!;
      const kind = l.source_type === "audio" ? "voice recording" : "slides/PDF";
      const who = l.is_own ? "uploaded by this student" : "shared by a classmate";
      context += `\n### Lecture "${l.display_title}" (course "${l.course_name}", ${kind}, ${who}, uploaded ${cairoTime(l.created_at)})\n`;
    }
    context += `[${c.chunk_id}] ${chunkLabel(c)} ${c.text.replace(/\s+/g, " ")}\n`;
  }
  const styleLine = await prefs.coachStyle(preferenceStore, uid);
  const history = (Array.isArray(body.history) ? body.history as Json[] : []).slice(-8)
    .map((h) => `${h.is_user ? "Student" : "Coach"}: ${String(h.text ?? "").slice(0, 500)}`).join("\n");
  const lectureIndex = lectures.map((l) => `- "${l.display_title}" (course "${l.course_name}", uploaded ${cairoTime(l.created_at)})`).join("\n");
  const prompt = buildPrompt({
    role: "You are Study Coach, a tutor for an Egyptian university student.",
    task: [
      `Answer the student's last message. The course open in the app is "${course.name ?? ""}", but the lectures in the context come from all of the student's courses.`,
      `Today is ${cairoTime(new Date().toISOString())} (Cairo time).`,
    ],
    rules: [
      "FIRST look for the answer in the lecture excerpts in the context. If they cover the question, answer FROM THEM: explain what the professor said, in the professor's terms and order, and say which lecture it is from (by title, course and upload date, never by id). A lecture from another course counts too. Add your own knowledge only to fill a small gap, and say that part is extra.",
      `When the lectures cover it, set is_grounded true and give 1 to ${CHAT_QUOTES} quotes: each has the chunk_id of the excerpt and quote, a short sentence copied word for word from that excerpt (the professor's exact words, same language and script). Pick the excerpts that best answer the question.`,
      "When several lectures cover it, prefer the ones uploaded by this student (their own recordings) and quote at least one of them.",
      byMeaning
        ? "The list of lectures in the context is complete and current, and the excerpts are the parts of them closest in meaning to the question. Trust both over anything the coach said earlier in this conversation (for example an earlier reply saying a lecture was missing)."
        : "The lecture list in the context is complete and current. Trust it over anything the coach said earlier in this conversation (for example an earlier reply saying a lecture was missing).",
      "Only if no excerpt covers it: set is_grounded false, give no quotes, start by saying it is not in their lectures yet, then teach it from your own knowledge at university level.",
      styleLine,
      "Interpret abbreviations in the context of this course (in an AI course 'LM' means language model, 'LLM' large language model).",
      "Structure: a one-line direct answer, then the explanation, then a short example if useful, then one short check-your-understanding question.",
      "Reply in the same language and dialect the student used (Egyptian Arabic, English, or a natural mix; keep technical terms in English).",
      "Plain text only: no markdown symbols like ** or #. Separate paragraphs with a blank line, and put every list item on its own line starting with '• '. About 100-220 words. Do not repeat the quotes inside the answer.",
    ],
    context: [
      `Topics of the open course: ${topics.map((t) => t.name).join(", ")}.`,
      byMeaning && lectureIndex ? `Lectures in the student's courses (the open course first):\n${lectureIndex}` : "",
      context
        ? `${byMeaning ? "Excerpts from these lectures closest in meaning to the question" : "Below are the lectures in the student's courses (the open course first)"}: transcripts of what their professor said and slide text. Each excerpt starts with its id in [brackets]. Transcripts are often Egyptian Arabic with English terms written in Arabic letters (for example "السوبر فايزد" = supervised).\n${context}`
        : "The student has not uploaded any lectures for this course yet.",
      history ? `Conversation so far:\n${history}` : "",
      `Student: ${message}`,
    ],
    format: "Return JSON: answer, is_grounded, quotes, and lecture_id (null; the server fills it).",
  });
  try {
    const out = await gemini([{ text: prompt }], CHAT_SCHEMA, TEMPERATURE.tutor);
    const known = new Map(excerpts.map((c) => [c.chunk_id, c]));
    const quotes = ((out.quotes as Json[]) ?? []).map((q) => chatQuote(known.get(String(q.chunk_id)), String(q.quote ?? ""), byId))
      .filter((q): q is Json => q !== null).slice(0, CHAT_QUOTES);
    const isGrounded = Boolean(out.is_grounded) && quotes.length > 0;
    const first = quotes[0];
    const answer = String(out.answer ?? "").replace(/\s+•\s/g, "\n• ").replace(/\n{3,}/g, "\n\n").trim();
    return {
      answer,
      lecture_id: first?.lecture_id ?? null,
      lecture_title: first?.lecture_title ?? null,
      source: "gemini",
      is_grounded: isGrounded,
      quotes: isGrounded ? quotes : [],
    };
  } catch (error) {
    // No canned answer: quoting the newest lecture's summary here answered
    // unrelated questions with unrelated lectures. An empty answer makes the
    // app say the coach couldn't be reached.
    console.error("chat failed", error);
    return { answer: "", lecture_id: null, lecture_title: null, source: "unavailable", is_grounded: false, quotes: [] };
  }
}

/**
 * A quote the app can show and play. The text and times come from the stored
 * excerpt, so neither can be made up: the model's quote is kept only when it is
 * really in that excerpt, otherwise the excerpt itself is quoted.
 */
function chatQuote(chunk: ChatChunk | undefined, quote: string, lectures: Map<number, Json>): Json | null {
  if (!chunk) return null;
  const normal = (t: string) => t.replace(/\s+/g, " ").trim();
  const said = normal(quote);
  const text = said.length >= 8 && normal(chunk.text).includes(said) ? said : normal(chunk.text);
  const lecture = lectures.get(chunk.lecture_id)!;
  return {
    chunk_id: chunk.chunk_id,
    lecture_id: chunk.lecture_id,
    lecture_title: lecture.display_title,
    text: text.length > QUOTE_CHARS ? `${text.slice(0, QUOTE_CHARS - 1)}…` : text,
    start_s: clampTime(chunk.start_s, lecture.duration_s as number | null),
    end_s: clampTime(chunk.end_s, lecture.duration_s as number | null),
    slide_no: chunk.slide_no,
    has_audio: lecture.source_type === "audio" && chunk.start_s != null,
  };
}

/**
 * The lectures the coach may draw on: done lectures in every course the student
 * is in (a recording saved under another course still counts), the student's
 * own uploads first, then the open course, newest first in each group. Lectures
 * whose transcript was replaced by a stand-in (old "reading" fallback) are left
 * out, so placeholder text is never quoted as the teacher's words.
 */
async function chatLectures(uid: string, courseId: number): Promise<Json[]> {
  const mine = (must(await db.from("course_members").select("course_id").eq("user_id", uid)) as Json[])
    .map((row) => row.course_id as number);
  if (!mine.length) return [];
  const names = new Map(
    (must(await db.from("courses").select("course_id,name").in("course_id", mine)) as Json[])
      .map((row) => [row.course_id as number, String(row.name ?? "")]),
  );
  const rows = must(
    await db.from("lectures").select("lecture_id,course_id,title,source_type,created_at,uploaded_by").in("course_id", mine)
      .eq("status", "done").order("created_at", { ascending: false }).limit(500),
  ) as Json[];
  const jobs = rows.length
    ? must(
      await db.from("jobs").select("lecture_id,payload").in("lecture_id", rows.map((r) => r.lecture_id))
        .neq("job_type", "quiz_attempt").order("job_id", { ascending: true }),
    ) as Json[]
    : [];
  const latest = new Map(jobs.map((j) => [j.lecture_id as number, (j.payload ?? {}) as Json]));
  const rank = (l: Json) => (l.uploaded_by === uid ? 0 : l.course_id === courseId ? 1 : 2);
  return rows
    .filter((l) => !((latest.get(l.lecture_id as number)?.fallbacks as string[] | undefined) ?? []).includes("reading"))
    .sort((a, b) => rank(a) - rank(b))
    .slice(0, CHAT_LECTURES)
    .map((l) => {
      const payload = latest.get(l.lecture_id as number) ?? {};
      const isAudio = l.source_type === "audio";
      return {
        ...l,
        is_own: l.uploaded_by === uid,
        course_name: names.get(l.course_id as number) ?? "",
        // Recordings all share one default title, so the date tells them apart.
        display_title: isAudio ? `${l.title} · ${cairoTime(l.created_at)}` : l.title,
        duration_s: Number(payload.duration_s) > 0 ? Number(payload.duration_s) : null,
      };
    });
}

/** "2026-12-19 19:12" in Cairo time, for a UTC timestamp. */
function cairoTime(value: unknown): string {
  const date = new Date(String(value));
  if (Number.isNaN(date.getTime())) return "";
  return date.toLocaleString("sv-SE", { timeZone: "Africa/Cairo", hour12: false }).slice(0, 16);
}

/** A transcript time kept inside the recording's real length. */
function clampTime(seconds: number | null, duration: number | null): number | null {
  if (seconds == null) return null;
  return duration ? Math.min(seconds, Math.max(0, duration - 1)) : seconds;
}

// ------------------------------------------------------------------ clearer explanation (F20)

const PICKS_PER_STUDENT = 200;
const CLASS_PICKS = 2000;

const preferenceStore: prefs.PreferenceStore = {
  async question(questionId) {
    const rows = must(
      await db.from("quiz_questions").select("question_id,course_id,lecture_id,topic_id,stem,choices,answer_index")
        .eq("question_id", questionId).limit(1),
    ) as Json[];
    return rows.length ? { ...rows[0], choices: ((rows[0].choices as unknown[]) ?? []).map(String) } as prefs.Question : null;
  },
  requireMember,
  async hasAnswered(uid, questionId) {
    const rows = must(
      await db.from("quiz_attempts").select("attempt_id").eq("user_id", uid).eq("question_id", questionId).limit(1),
    ) as Json[];
    return rows.length > 0;
  },
  async explanations(questionId, lang) {
    return must(
      await db.from("quiz_explanations").select("explanation_id,question_id,style,lang,text,chunk_id")
        .eq("question_id", questionId).eq("lang", lang),
    ) as prefs.Explanation[];
  },
  async saveExplanations(rows) {
    must(await db.from("quiz_explanations").upsert(rows, { onConflict: "question_id,style,lang", ignoreDuplicates: true }));
    return await preferenceStore.explanations(rows[0].question_id, rows[0].lang);
  },
  async chunks(lectureId) {
    return must(
      await db.from("lecture_chunks").select("chunk_id,text,slide_no,topic_id").eq("lecture_id", lectureId).order("chunk_id"),
    ) as prefs.Chunk[];
  },
  async lectureTitle(lectureId) {
    const rows = must(await db.from("lectures").select("title").eq("lecture_id", lectureId).limit(1)) as Json[];
    return rows.length ? String(rows[0].title ?? "") || null : null;
  },
  async picks(uid) {
    return must(
      await db.from("explanation_preferences").select("question_id,chosen_style,rejected_style").eq("user_id", uid)
        .order("created_at", { ascending: false }).limit(PICKS_PER_STUDENT),
    ) as prefs.Pick[];
  },
  async classPicks(uid) {
    return must(
      await db.from("explanation_preferences").select("question_id,chosen_style,rejected_style").neq("user_id", uid)
        .order("created_at", { ascending: false }).limit(CLASS_PICKS),
    ) as prefs.Pick[];
  },
  async savePick(uid, row) {
    must(await db.from("explanation_preferences").upsert({
      user_id: uid, question_id: row.question_id,
      chosen_id: row.chosen.explanation_id, rejected_id: row.rejected.explanation_id,
      chosen_style: row.chosen.style, rejected_style: row.rejected.style, created_at: now(),
    }, { onConflict: "user_id,question_id" }));
  },
};

const explanationLlm: prefs.Llm = (prompt, schema, temperature) =>
  gemini([{ text: prompt }], schema, temperature, { maxTokens: 2048, timeoutMs: 40_000 });

/** Runs a preferences handler and turns its errors into the API's HTTP errors. */
async function preferenceCall(run: () => Promise<Json>, status = 200): Promise<Response> {
  try {
    return json(await run(), status);
  } catch (error) {
    if (error instanceof prefs.PreferenceError) throw new HttpError(error.status, error.message);
    throw error;
  }
}

// ------------------------------------------------------------------ voice

// A spoken question for the coach: a short clip, transcribed with the same
// Gemini path and rules as lecture audio (transcribeWindow), then the app
// sends the text to POST /chat like a typed message.
const VOICE_MAX_BYTES = 5_000_000;
const VOICE_MAX_S = 120;
const VOICE_TYPES = new Set([
  "audio/aac", "audio/mp4", "audio/m4a", "audio/x-m4a", "audio/mpeg", "audio/wav", "audio/x-wav", "audio/webm", "audio/ogg",
]);
const VOICE_SCHEMA = {
  type: "OBJECT",
  properties: { text: { type: "STRING" }, lang: { type: "STRING" } },
  required: ["text", "lang"],
};

async function transcribeQuestion(req: Request, uid: string, url: URL): Promise<Json> {
  const courseId = positiveInt(url.searchParams.get("course_id"), "course_id");
  await requireMember(uid, courseId);
  const media = (req.headers.get("content-type") ?? "").split(";")[0].trim().toLowerCase();
  if (!VOICE_TYPES.has(media)) throw new HttpError(415, "Unsupported audio type");
  const bytes = new Uint8Array(await req.arrayBuffer());
  if (!bytes.length) throw new HttpError(422, "Audio is required");
  if (bytes.length > VOICE_MAX_BYTES) throw new HttpError(413, "Voice question is too long");
  const seconds = audioDuration(bytes);
  if (seconds !== null && seconds > VOICE_MAX_S + 5) throw new HttpError(413, "Voice question is too long");
  const course = (must(await db.from("courses").select("name").eq("course_id", courseId).limit(1)) as Json[])[0] ?? {};
  const topics = await courseTopics(courseId);
  let out: Json;
  try {
    out = await gemini([await geminiFilePart(media, bytes, false), {
      text: buildPrompt({
        role: "You transcribe a university student's spoken questions, often Egyptian Arabic mixed with English terms.",
        task: `This is a student asking their study coach a question out loud, about the course "${course.name ?? ""}". Transcribe the whole recording.`,
        rules: [
          "Write what the speaker says in the script they say it in: do not translate, correct grammar or convert dialect to Modern Standard Arabic.",
          "Do not answer the question and do not add words that were not said.",
          "If there is no speech, text is an empty string.",
        ],
        context: topics.length ? `Course terms that may come up: ${topics.map((t) => t.name).join(", ")}.` : "",
        format: "JSON with text and lang ('ar', 'en' or 'mixed'). Return JSON only.",
      }),
    }], VOICE_SCHEMA, TEMPERATURE.voice_question, transcriptLimits(seconds ?? VOICE_MAX_S));
  } catch (error) {
    console.error("voice transcription failed", error);
    throw new HttpError(503, "Could not transcribe the question");
  }
  const text = String(out.text ?? "").replace(/\s+/g, " ").trim().slice(0, 2000);
  const lang = ["ar", "en", "mixed"].includes(String(out.lang)) ? String(out.lang) : "mixed";
  return { text, lang, duration_s: seconds };
}

// ------------------------------------------------------------------ profile, exam dates, streak
// Gap F25. The rules (days, streak, checks) are in profile.ts with their tests.
import {
  addDays,
  cleanProfilePatch,
  cleanStudySession,
  daysBetween,
  DEFAULT_TIME_ZONE,
  InvalidInput,
  isTimeZone,
  localDay,
  parseExamDate,
  STREAK_LOOKBACK_DAYS,
  streakFrom,
  studySessionKey,
  WEEK_DAYS,
  weeklyMinutes,
} from "./profile.ts";


const ZONE_SETTING = Deno.env.get("STUDY_TIME_ZONE") ?? DEFAULT_TIME_ZONE;
const STUDY_TIME_ZONE = isTimeZone(ZONE_SETTING) ? ZONE_SETTING : DEFAULT_TIME_ZONE;
const SESSION_CONFLICT = "user_id,source,source_key,studied_on";

function studyToday(): string {
  return localDay(new Date(), STUDY_TIME_ZONE);
}

/** Runs a profile.ts check and answers bad input with 422. */
function checked<T>(check: () => T): T {
  try {
    return check();
  } catch (error) {
    if (error instanceof InvalidInput) throw new HttpError(422, error.message);
    throw error;
  }
}

async function jsonBody(req: Request): Promise<Json> {
  try {
    return await req.json();
  } catch {
    throw new HttpError(422, "Body must be JSON");
  }
}

async function examDates(uid: string, today: string): Promise<Json[]> {
  const rows = must(
    await db.from("exam_dates").select("course_id,exam_on,updated_at").eq("user_id", uid).order("exam_on"),
  ) as Json[];
  return rows.map((row) => ({ ...row, days_left: daysBetween(today, row.exam_on as string) }));
}

/** The streak and the last 7 days' minutes, from study sessions and quiz answers. */
async function studyStats(uid: string, today: string): Promise<Json> {
  const [days, week] = await Promise.all([
    db.rpc("api_study_days", {
      p_user_id: uid,
      p_since: addDays(today, -STREAK_LOOKBACK_DAYS),
      p_time_zone: STUDY_TIME_ZONE,
    }),
    db.from("study_sessions").select("studied_on,minutes").eq("user_id", uid)
      .gte("studied_on", addDays(today, -(WEEK_DAYS - 1))),
  ]);
  const dayRows = must(days) as Json[];
  const weekRows = must(week) as { studied_on: string; minutes: number }[];
  return {
    ...streakFrom(dayRows.map((row) => String(row.studied_on).slice(0, 10)), today),
    weekly_minutes: weeklyMinutes(weekRows, today),
  };
}

/** The student's own row; university and faculty read as "" until migration 0024 is applied. */
async function profileRow(uid: string): Promise<Json | null> {
  const full = await db.from("users").select("display_name,locale,daily_minutes,university,faculty")
    .eq("user_id", uid).limit(1);
  if (full.error?.code !== "42703") return (must(full) as Json[])[0] ?? null;
  const old = await db.from("users").select("display_name,locale,daily_minutes").eq("user_id", uid).limit(1);
  const row = (must(old) as Json[])[0];
  return row ? { ...row, university: "", faculty: "" } : null;
}

async function profile(uid: string): Promise<Json> {
  const today = studyToday();
  const [users, exams, stats] = await Promise.all([
    profileRow(uid),
    examDates(uid, today),
    studyStats(uid, today),
  ]);
  const user = users ?? { display_name: "", locale: "ar", daily_minutes: 60, university: "", faculty: "" };
  return { user_id: uid, ...user, time_zone: STUDY_TIME_ZONE, today, ...stats, exam_dates: exams };
}

async function updateProfile(uid: string, body: Json): Promise<Json> {
  const patch = checked(() => cleanProfilePatch(body));
  must(
    await db.from("users").upsert({ user_id: uid, ...patch, updated_at: now() }, { onConflict: "user_id" })
      .select("user_id"),
  );
  return await profile(uid);
}

async function setExamDate(uid: string, courseId: number, body: Json): Promise<Json> {
  await requireMember(uid, courseId);
  for (const key of Object.keys(body ?? {})) if (key !== "exam_on") throw new HttpError(422, `Unknown field ${key}`);
  const today = studyToday();
  const examOn = checked(() => parseExamDate(body?.exam_on, today));
  must(
    await db.from("exam_dates").upsert(
      { user_id: uid, course_id: courseId, exam_on: examOn, updated_at: now() },
      { onConflict: "user_id,course_id" },
    ).select("course_id"),
  );
  return { course_id: courseId, exam_on: examOn, days_left: daysBetween(today, examOn) };
}

async function clearExamDate(uid: string, courseId: number): Promise<Json> {
  must(await db.from("exam_dates").delete().eq("user_id", uid).eq("course_id", courseId).select("course_id"));
  return { course_id: courseId, exam_on: null, days_left: null };
}

/** Counts a checked plan task, a finished quiz or a read lecture toward today. */
async function addStudySession(uid: string, body: Json): Promise<Json> {
  const session = checked(() => cleanStudySession(body));
  if (session.course_id !== null) await requireMember(uid, session.course_id);
  const today = studyToday();
  must(
    await db.from("study_sessions").upsert(
      { user_id: uid, ...session, studied_on: today },
      { onConflict: SESSION_CONFLICT },
    ).select("session_id"),
  );
  return { studied_on: today, ...(await studyStats(uid, today)) };
}

/** Takes back today's session, such as a plan task unchecked by mistake. */
async function removeStudySession(uid: string, params: URLSearchParams): Promise<Json> {
  const key = checked(() => studySessionKey(params));
  const today = studyToday();
  must(
    await db.from("study_sessions").delete().eq("user_id", uid).eq("source", key.source)
      .eq("source_key", key.source_key).eq("studied_on", today).select("session_id"),
  );
  return { studied_on: today, ...(await studyStats(uid, today)) };
}

// ------------------------------------------------------------------ topic detail

import { historyChange, HISTORY_POINTS, pickQuotes, type QuoteChunk, quoteRow, trimHistory } from "./topic_detail.ts";

const QUOTE_CANDIDATES = 200;

/** `GET /courses/{cid}/topics/{tid}`: one topic's mastery history, tries and lecture quotes. */
async function topicDetail(uid: string, courseId: number, topicId: number): Promise<Json> {
  await requireMember(uid, courseId);
  const topics = must(
    await db.from("course_topics").select("topic_id,course_id,name,description").eq("topic_id", topicId)
      .eq("course_id", courseId).limit(1),
  ) as Json[];
  if (!topics.length) throw new HttpError(404, "Topic not found");
  const current = must(
    await db.from("topic_mastery").select("mastery,updated_at").eq("user_id", uid).eq("topic_id", topicId).limit(1),
  ) as Json[];
  const history = must(
    await db.from("topic_mastery_history").select("mastery,recorded_at").eq("user_id", uid).eq("topic_id", topicId)
      .order("recorded_at", { ascending: false }).limit(HISTORY_POINTS * 10),
  ) as { mastery: number; recorded_at: string }[];
  const first = must(
    await db.from("topic_mastery_history").select("mastery,recorded_at").eq("user_id", uid).eq("topic_id", topicId)
      .order("recorded_at").limit(1),
  ) as { mastery: number; recorded_at: string }[];
  const tries = must(
    await db.from("quiz_attempts").select("is_correct").eq("user_id", uid).eq("topic_id", topicId),
  ) as Json[];
  return {
    ...topics[0],
    mastery: current[0]?.mastery ?? null,
    mastery_updated_at: current[0]?.updated_at ?? null,
    history: trimHistory(history),
    change: historyChange([...first, ...history]),
    attempts: tries.length,
    correct: tries.filter((t) => t.is_correct === true).length,
    quotes: await topicQuotes(courseId, topicId),
  };
}

/** A few lecture excerpts Model C tagged with the topic, from the course's finished lectures. */
async function topicQuotes(courseId: number, topicId: number): Promise<Json[]> {
  const chunks = must(
    await db.from("lecture_chunks").select("chunk_id,lecture_id,text,topic_confidence,start_s,slide_no")
      .eq("course_id", courseId).eq("topic_id", topicId).limit(QUOTE_CANDIDATES),
  ) as unknown as QuoteChunk[];
  if (!chunks.length) return [];
  const lectures = must(
    await db.from("lectures").select("lecture_id,title").eq("status", "done")
      .in("lecture_id", [...new Set(chunks.map((c) => c.lecture_id))]),
  ) as Json[];
  const titles = new Map(lectures.map((l) => [l.lecture_id as number, String(l.title ?? "")]));
  return pickQuotes(chunks.filter((c) => titles.has(c.lecture_id)))
    .map((c) => quoteRow(c, titles.get(c.lecture_id) ?? ""));
}

// ------------------------------------------------------------------ account deletion

import { type AccountStore, deleteAccount, InvalidDeleteRequest, parseDeleteRequest } from "./account.ts";

const accountStore: AccountStore = {
  async uploadedLectures(uid) {
    const uploads = must(await db.from("lecture_uploads").select("lecture_id").eq("user_id", uid)) as Json[];
    const ids = uploads.map((u) => u.lecture_id as number);
    const fields = "lecture_id,course_id,storage_path";
    const byUploader = must(await db.from("lectures").select(fields).eq("uploaded_by", uid)) as Json[];
    const byUpload = ids.length ? must(await db.from("lectures").select(fields).in("lecture_id", ids)) as Json[] : [];
    return [...byUploader, ...byUpload].map((l) => ({
      lecture_id: l.lecture_id as number,
      course_id: l.course_id as number,
      storage_path: (l.storage_path as string | null) ?? null,
    }));
  },
  async sharedCourses(uid, courseIds) {
    if (!courseIds.length) return new Set();
    const others = must(
      await db.from("course_members").select("course_id").in("course_id", courseIds).neq("user_id", uid),
    ) as Json[];
    return new Set(others.map((r) => r.course_id as number));
  },
  async deleteLectures(lectureIds) {
    must(await db.from("lectures").delete().in("lecture_id", lectureIds));
  },
  async removeFiles(paths) {
    const { error } = await db.storage.from(BUCKET).remove(paths);
    if (error) {
      console.error("account deletion: files not removed:", error);
      throw error;
    }
  },
  async ownFiles(uid) {
    const prefix = `uploads/${uid}`;
    const { data } = await db.storage.from(BUCKET).list(prefix, { limit: 1000 });
    return (data ?? []).map((f) => `${prefix}/${f.name}`);
  },
  async deleteAuthUser(uid) {
    const { error } = await db.auth.admin.deleteUser(uid);
    if (error) throw error;
  },
};

/** `DELETE /me` with `{ "confirm": "DELETE" }`: removes the student's account and what is theirs alone. */
async function deleteMe(uid: string, body: Json): Promise<Json> {
  try {
    parseDeleteRequest(body);
  } catch (error) {
    if (error instanceof InvalidDeleteRequest) throw new HttpError(422, error.message);
    throw error;
  }
  try {
    const result = await deleteAccount(accountStore, uid);
    console.log(`account deleted: ${result.deleted_lectures} own lectures, ${result.kept_shared_lectures} kept for classes`);
    return { ...result };
  } catch (error) {
    if (error instanceof HttpError) throw error;
    console.error("account deletion failed:", error);
    throw new HttpError(503, "Could not delete the account right now");
  }
}

// ------------------------------------------------------------------ flashcard reviews

import { type CardReview, InvalidReview, nextReview, parseReviewPick, withReview } from "./card_reviews.ts";

const REVIEW_FIELDS = "card_id,box,is_known,due_on,review_count";
const DUE_CARDS_LIMIT = 60;

/** The student's saved review of each of these cards. */
async function cardReviews(uid: string, cardIds: number[]): Promise<Map<number, CardReview>> {
  if (!cardIds.length) return new Map();
  const rows = must(
    await db.from("flashcard_reviews").select(REVIEW_FIELDS).eq("user_id", uid).in("card_id", cardIds),
  ) as Json[];
  return new Map(rows.map((r) => [r.card_id as number, r as unknown as CardReview]));
}

/** `GET /lectures/{id}/flashcards` for one student: the deck plus their review of each card. */
async function studentFlashcards(uid: string, lectureId: number): Promise<Json[]> {
  const cards = await lectureFlashcards(lectureId);
  const reviews = await cardReviews(uid, cards.map((c) => c.card_id as number));
  const today = studyToday();
  return cards.map((c) => withReview(c, reviews.get(c.card_id as number), today));
}

/** `POST /flashcards/{id}/reviews`: keeps "I know it" / "review again" and when the card is due next. */
async function reviewFlashcard(uid: string, cardId: number, body: Json): Promise<Json> {
  let isKnown: boolean;
  try {
    isKnown = parseReviewPick(body);
  } catch (error) {
    if (error instanceof InvalidReview) throw new HttpError(422, error.message);
    throw error;
  }
  const cards = must(await db.from("flashcards").select("card_id,lecture_id").eq("card_id", cardId).limit(1)) as Json[];
  if (!cards.length) throw new HttpError(404, "Flashcard not found");
  await visibleLecture(uid, cards[0].lecture_id as number).catch((error) => {
    throw error instanceof HttpError && error.status === 404 ? new HttpError(404, "Flashcard not found") : error;
  });
  const previous = (await cardReviews(uid, [cardId])).get(cardId) ?? null;
  const next = nextReview(previous, isKnown, studyToday());
  must(
    await db.from("flashcard_reviews").upsert(
      { user_id: uid, card_id: cardId, lecture_id: cards[0].lecture_id, ...next, reviewed_at: now() },
      { onConflict: "user_id,card_id" },
    ),
  );
  return { card_id: cardId, lecture_id: cards[0].lecture_id, review: next, is_due: false };
}

/** `GET /flashcards/due`: cards due today or earlier from the student's courses, longest overdue first. */
async function dueFlashcards(uid: string, courseId: number | null): Promise<Json[]> {
  const today = studyToday();
  const due = must(
    await db.from("flashcard_reviews").select(`${REVIEW_FIELDS},lecture_id`).eq("user_id", uid)
      .lte("due_on", today).order("due_on").order("card_id").limit(DUE_CARDS_LIMIT),
  ) as Json[];
  if (!due.length) return [];
  const lectureIds = [...new Set(due.map((r) => r.lecture_id as number))];
  const courses = new Set(
    (must(await db.from("course_members").select("course_id").eq("user_id", uid)) as Json[]).map((r) => r.course_id),
  );
  const lectures = (must(
    await db.from("lectures").select("lecture_id,course_id,title").in("lecture_id", lectureIds),
  ) as Json[]).filter((l) => courses.has(l.course_id) && (courseId === null || l.course_id === courseId));
  const byLecture = new Map(lectures.map((l) => [l.lecture_id as number, l]));
  const out: Json[] = [];
  for (const lectureId of lectureIds.filter((id) => byLecture.has(id))) {
    const lecture = byLecture.get(lectureId)!;
    for (const card of await lectureFlashcards(lectureId)) {
      const review = due.find((r) => r.card_id === card.card_id);
      if (!review) continue;
      out.push({
        ...withReview(card, review as unknown as CardReview, today),
        lecture_id: lectureId,
        course_id: lecture.course_id,
        lecture_title: lecture.title,
      });
    }
  }
  return out.sort((a, b) =>
    String((a.review as Json).due_on).localeCompare(String((b.review as Json).due_on)) ||
    (a.card_id as number) - (b.card_id as number)
  );
}

// ------------------------------------------------------------------ week plan

/**
 * `GET /study-plan/week`: every course's plan spread over the next 7 days up to its exam,
 * and the latest change to it with its reason (plan_week.ts).
 */
async function weekPlan(uid: string): Promise<Json> {
  const today = studyToday();
  const memberRows = must(await db.from("course_members").select("course_id").eq("user_id", uid)) as Json[];
  const courseIds = memberRows.map((row) => row.course_id as number);
  const [topicRows, examRows, userRows] = await Promise.all([
    courseIds.length
      ? db.from("course_topics").select("topic_id,course_id").in("course_id", courseIds)
      : Promise.resolve({ data: [], error: null }),
    db.from("exam_dates").select("course_id,exam_on").eq("user_id", uid),
    db.from("users").select("daily_minutes").eq("user_id", uid).limit(1),
  ]);
  const courseOfTopic = new Map((must(topicRows) as Json[]).map((r) => [r.topic_id as number, r.course_id as number]));
  const exams: Record<string, string> = {};
  for (const row of must(examRows) as Json[]) {
    if (courseIds.includes(row.course_id as number)) exams[String(row.course_id)] = String(row.exam_on);
  }
  const dailyMinutes = ((must(userRows) as Json[])[0]?.daily_minutes as number | undefined) ?? 60;
  const items = courseOfTopic.size
    ? must(
      await db.from("study_plan_items").select("topic_id,position,action,minutes,mastery").eq("user_id", uid)
        .in("topic_id", [...courseOfTopic.keys()]),
    ) as unknown as PlanItemRow[]
    : [];
  const courses: CoursePlanInput[] = courseIds.map((courseId) => ({
    course_id: courseId,
    exam_on: exams[String(courseId)] ?? null,
    items: items.filter((item) => courseOfTopic.get(item.topic_id) === courseId),
  })).filter((course) => course.items.length);
  const days = buildWeek(courses, today, dailyMinutes);
  const change = await trackPlanChange(uid, today, dailyMinutes, exams, days, courseOfTopic);
  return { today, daily_minutes: dailyMinutes, days, change };
}

/** A quiz counts as the reason for a change only within this window. */
const QUIZ_REASON_WINDOW_MS = 12 * 3_600_000;

/** The later of [since] and [windowMs] ago, as an ISO time. */
function latest(since: string, windowMs: number): string {
  const floor = Date.now() - windowMs;
  return new Date(Math.max(new Date(since).getTime(), floor)).toISOString();
}

function examChanges(before: Record<string, string>, after: Record<string, string>): ExamChange[] {
  const ids = new Set([...Object.keys(before), ...Object.keys(after)]);
  return [...ids].filter((id) => before[id] !== after[id])
    .map((id) => ({ course_id: Number(id), exam_on: after[id] ?? null }));
}

/**
 * Compares the week with the one the student saw last, saves the new one, and records a
 * change when something the student did explains it. Never fails the request: before
 * migration 0017 is applied the plan simply comes without a change.
 */
async function trackPlanChange(
  uid: string, today: string, dailyMinutes: number, exams: Record<string, string>, days: WeekDay[],
  courseOfTopic: Map<number, number>,
): Promise<Json | null> {
  try {
    const saved = { computed_on: today, daily_minutes: dailyMinutes, exam_dates: exams, days, updated_at: now() };
    const prevRows = must(
      await db.from("study_plan_weeks").select("computed_on,daily_minutes,exam_dates,days,updated_at").eq("user_id", uid)
        .limit(1),
    ) as Json[];
    if (!prevRows.length) {
      must(await db.from("study_plan_weeks").upsert({ user_id: uid, ...saved }, { onConflict: "user_id", ignoreDuplicates: true }));
      return await latestPlanChange(uid);
    }
    const prev = prevRows[0];
    const items = diffWeeks(prev.days as WeekDay[], days, today);
    const attempts = courseOfTopic.size
      ? must(
        await db.from("quiz_attempts").select("topic_id,is_correct").eq("user_id", uid)
          .gt("created_at", latest(prev.updated_at as string, QUIZ_REASON_WINDOW_MS))
          .in("topic_id", [...courseOfTopic.keys()]).limit(500),
      ) as { topic_id: number; is_correct: boolean }[]
      : [];
    const before = prev.daily_minutes as number;
    const reason: ChangeReason = {
      quiz_results: quizResults(attempts, courseOfTopic),
      exam_changes: examChanges((prev.exam_dates ?? {}) as Record<string, string>, exams),
      daily_minutes: before !== dailyMinutes ? { from: before, to: dailyMinutes } : null,
    };
    // Quiz answers that changed nothing yet are kept: the worker may still be updating the plan.
    if (items.length || prev.computed_on !== today || reason.exam_changes.length || reason.daily_minutes) {
      // Only the request that replaced the week it read records the change, so two
      // requests at once don't record it twice.
      const updated = must(
        await db.from("study_plan_weeks").update(saved).eq("user_id", uid).eq("updated_at", prev.updated_at)
          .select("user_id"),
      ) as Json[];
      if (updated.length && items.length && hasCause(reason)) {
        must(await db.from("study_plan_changes").insert({ user_id: uid, reason, items }));
      }
    }
    return await latestPlanChange(uid);
  } catch (error) {
    console.error("plan change tracking skipped", error);
    return null;
  }
}

async function latestPlanChange(uid: string): Promise<Json | null> {
  const rows = must(
    await db.from("study_plan_changes").select("change_id,reason,items,created_at").eq("user_id", uid)
      .order("created_at", { ascending: false }).limit(1),
  ) as Json[];
  return rows.length && isRecent(rows[0].created_at as string, new Date()) ? rows[0] : null;
}

// ------------------------------------------------------------------ notifications
// Audit rows 2 and 3 (migration 0016). The database writes the notices; the rules are in
// notifications.ts with their tests.
import {
  InvalidNoticeInput,
  isMissingNotices,
  NOTICE_COLUMNS,
  noticeLimit,
  noticeList,
  readNoticeIds,
  unavailableNoticeList,
} from "./notifications.ts";

const UNREAD_SCAN_LIMIT = 500;

function noticeInput<T>(check: () => T): T {
  try {
    return check();
  } catch (error) {
    if (error instanceof InvalidNoticeInput) throw new HttpError(422, error.message);
    throw error;
  }
}

async function memberCourseIds(uid: string): Promise<Set<number>> {
  const rows = must(await db.from("course_members").select("course_id").eq("user_id", uid)) as Json[];
  return new Set(rows.map((row) => row.course_id as number));
}

/** Unread notices of courses the student is still in, as the list shows them. */
async function unreadCount(uid: string, courseIds: Set<number>): Promise<number | null> {
  const { data, error } = await db.from("notifications").select("course_id").eq("user_id", uid)
    .is("read_at", null).limit(UNREAD_SCAN_LIMIT);
  if (error) {
    if (isMissingNotices(error)) return null;
    must({ data, error });
  }
  return (data as Json[]).filter((row) => row.course_id === null || courseIds.has(row.course_id as number)).length;
}

/** The student's notices, newest first. Writes the exam notices due today first. */
async function listNotifications(uid: string, params: URLSearchParams): Promise<Json> {
  const limit = noticeInput(() => noticeLimit(params.get("limit")));
  const sync = await db.rpc("api_sync_exam_notifications", { p_user_id: uid, p_today: studyToday() });
  if (sync.error) {
    if (isMissingNotices(sync.error)) return unavailableNoticeList();
    console.error("exam notices failed", sync.error); // the list still works without today's exam notice
  }
  const courseIds = await memberCourseIds(uid);
  const { data, error } = await db.from("notifications").select(NOTICE_COLUMNS).eq("user_id", uid)
    .order("created_at", { ascending: false }).order("notification_id", { ascending: false }).limit(limit);
  if (error) {
    if (isMissingNotices(error)) return unavailableNoticeList();
    must({ data, error });
  }
  const unread = await unreadCount(uid, courseIds);
  return noticeList(data as Json[], courseIds, unread ?? 0);
}

/** Marks the listed notices read, or all of them; answers the new unread count. */
async function markNotificationsRead(uid: string, body: unknown): Promise<Json> {
  const ids = noticeInput(() => readNoticeIds(body));
  let update = db.from("notifications").update({ read_at: now() }).eq("user_id", uid).is("read_at", null);
  if (ids) update = update.in("notification_id", ids);
  const { error } = await update.select("notification_id");
  if (error) {
    if (isMissingNotices(error)) return { unread_count: 0, is_available: false };
    must({ data: null, error });
  }
  const unread = await unreadCount(uid, await memberCourseIds(uid));
  return { unread_count: unread ?? 0, is_available: true };
}

async function optionalJsonBody(req: Request): Promise<unknown> {
  const text = await req.text();
  if (!text.trim()) return null;
  try {
    return JSON.parse(text);
  } catch {
    throw new HttpError(422, "Body must be JSON");
  }
}

// ------------------------------------------------------------------ quiz history

function checkedQuiz<T>(check: () => T): T {
  try {
    return check();
  } catch (error) {
    if (error instanceof InvalidQuizResult) throw new HttpError(422, error.message);
    throw error;
  }
}

/** Saves a finished quiz once per source_key; answers with the new history totals. */
async function saveQuizResult(uid: string, body: Json): Promise<Json> {
  const row = checkedQuiz(() => cleanQuizResult(body));
  await requireMember(uid, row.course_id);
  must(
    await db.from("quiz_results").upsert({ user_id: uid, ...row }, { onConflict: "user_id,source_key", ignoreDuplicates: true })
      .select("result_id"),
  );
  return await quizHistory(uid, null, 1);
}

/** The summary ("14 quizzes · 71% correct") and the newest finished quizzes, optionally for one course. */
async function quizHistory(uid: string, courseId: number | null, limit: number): Promise<Json> {
  if (courseId !== null) await requireMember(uid, courseId);
  const totals = await db.rpc("api_quiz_totals", { p_user_id: uid, p_course_id: courseId });
  if (totals.error) {
    console.error(totals.error);
    throw new HttpError(503, "Backend temporarily unavailable");
  }
  let query = db.from("quiz_results")
    .select("result_id,course_id,lecture_id,title,question_count,correct_count,elapsed_s,finished_at")
    .eq("user_id", uid);
  if (courseId !== null) query = query.eq("course_id", courseId);
  const items = must(await query.order("finished_at", { ascending: false }).limit(limit)) as Json[];
  return historySummary((totals.data as Json[] | null)?.[0], items);
}

// ------------------------------------------------------------------ router

async function route(req: Request): Promise<Response> {
  const url = new URL(req.url);
  // Works for /api/v1/x, /functions/v1/api/api/v1/x and /api/api/v1/x.
  const at = url.pathname.lastIndexOf("/v1/");
  const path = at >= 0 ? url.pathname.slice(at + 3) : (url.pathname.endsWith("/v1") ? "/" : url.pathname);
  const method = req.method;
  if (method === "OPTIONS") return new Response("ok", { headers: cors });
  if (path === "/health") {
    const health = await workerHealth(true);
    return json({
      status: "ok",
      worker: { configured: workerConfigured(), reachable: health.ok, status: health.status ?? null, models: health.models ?? null },
    });
  }

  const uid = await userId(req);
  const llm = llmContext.getStore();
  if (llm) Object.assign(llm, { userId: uid, feature: featureOf(path) });
  let m: RegExpMatchArray | null;

  if (path === "/usage" && method === "GET") return json(await fairUse.summary(uid));

  if (path === "/courses" && method === "GET") return json(await listCourses(uid));
  if (path === "/courses" && method === "POST") return json(await createCourse(uid, await req.json()), 201);
  if ((m = path.match(/^\/courses\/(\d+)\/join$/)) && method === "POST") {
    return json(await joinCourse(uid, positiveInt(m[1], "course_id")));
  }
  if ((m = path.match(/^\/courses\/(\d+)\/invite$/)) && method === "GET") {
    return json(await courseInvite(uid, positiveInt(m[1], "course_id")));
  }
  if ((m = path.match(/^\/invites\/([^/]+)$/)) && method === "GET") {
    return json(await invitePreview(uid, m[1]));
  }
  if ((m = path.match(/^\/invites\/([^/]+)\/join$/)) && method === "POST") {
    return json(await joinByInvite(uid, m[1]));
  }
  if ((m = path.match(/^\/courses\/(\d+)\/topics\/(\d+)$/)) && method === "GET") {
    return json(await topicDetail(uid, positiveInt(m[1], "course_id"), positiveInt(m[2], "topic_id")));
  }
  if ((m = path.match(/^\/courses\/(\d+)\/topics$/)) && method === "GET") {
    const courseId = positiveInt(m[1], "course_id");
    await requireMember(uid, courseId);
    return json(await courseTopics(courseId));
  }
  if ((m = path.match(/^\/courses\/(\d+)\/readiness$/)) && method === "GET") {
    const courseId = positiveInt(m[1], "course_id");
    await requireMember(uid, courseId);
    const ids = url.searchParams.getAll("topic_ids").concat(url.searchParams.getAll("topic_ids[]"))
      .map((v) => positiveInt(v, "topic_ids"));
    return json(await readiness(uid, courseId, ids));
  }
  if (path === "/lectures" && method === "GET") {
    const courseId = positiveInt(url.searchParams.get("course_id"), "course_id");
    await requireMember(uid, courseId);
    const rows = must(
      await db.from("lectures").select("lecture_id,course_id,title,source_type,status,created_at,uploaded_by")
        .eq("course_id", courseId).order("created_at", { ascending: false }).order("lecture_id", { ascending: false }),
    ) as Json[];
    const auth = req.headers.get("Authorization") ?? "";
    return json(await Promise.all(rows.map((r) => lectureForStudent(r, uid)).map((row) =>
      row.status === "done" ? { ...row, stage: "done", progress: 1 } : withProgress(row, auth)
    )));
  }
  if (path === "/lectures" && method === "POST") return json(await uploadLecture(req, uid, url), 202);
  if (path === "/lectures/uploads" && method === "POST") return json(await startUpload(req, uid, url), 201);
  if ((m = path.match(/^\/lectures\/uploads\/([A-Za-z0-9_-]+\.[A-Za-z0-9_-]+)$/))) {
    if (method === "GET") return json(await uploads.uploadState(partStore, await uploadTicket(uid, m[1])));
    if (method === "DELETE") {
      await uploads.removeUpload(partStore, await uploadTicket(uid, m[1]));
      return new Response(null, { status: 204, headers: cors });
    }
  }
  if ((m = path.match(/^\/lectures\/uploads\/([A-Za-z0-9_-]+\.[A-Za-z0-9_-]+)\/parts\/(\d+)$/)) && method === "PUT") {
    return json(await putUploadPart(req, uid, m[1], Number(m[2])));
  }
  if ((m = path.match(/^\/lectures\/uploads\/([A-Za-z0-9_-]+\.[A-Za-z0-9_-]+)\/complete$/)) && method === "POST") {
    return json(await completeUpload(req, uid, m[1], url), 202);
  }
  if ((m = path.match(/^\/lectures\/(\d+)$/)) && method === "GET") {
    const lecture = lectureForStudent(await visibleLecture(uid, positiveInt(m[1], "lecture_id")), uid);
    return json(await withProgress(lecture, req.headers.get("Authorization") ?? ""));
  }
  if ((m = path.match(/^\/lectures\/(\d+)\/process$/)) && method === "POST") {
    const lecture = await visibleLecture(uid, positiveInt(m[1], "lecture_id"));
    // @ts-ignore EdgeRuntime is provided by Supabase Edge Functions.
    EdgeRuntime.waitUntil(runJob(lecture.lecture_id as number, req.headers.get("Authorization") ?? ""));
    return json({ lecture_id: lecture.lecture_id, accepted: true }, 202);
  }
  if ((m = path.match(/^\/lectures\/(\d+)\/retry$/)) && method === "POST") {
    return await retryLecture(uid, positiveInt(m[1], "lecture_id"), req.headers.get("Authorization") ?? "");
  }
  if ((m = path.match(/^\/lectures\/(\d+)\/chunks$/)) && method === "GET") {
    const lecture = await visibleLecture(uid, positiveInt(m[1], "lecture_id"));
    const rows = must(
      await db.from("lecture_chunks").select("chunk_id,text,topic_id,start_s,end_s,slide_no")
        .eq("lecture_id", lecture.lecture_id).order("chunk_id"),
    );
    return json(rows);
  }
  if ((m = path.match(/^\/lectures\/(\d+)\/audio$/)) && method === "GET") {
    return json(await lectureAudio(await visibleLecture(uid, positiveInt(m[1], "lecture_id"))));
  }
  if ((m = path.match(/^\/lectures\/(\d+)\/summary$/)) && method === "GET") {
    const lecture = await visibleLecture(uid, positiveInt(m[1], "lecture_id"));
    const rows = must(
      await db.from("lecture_summaries").select("lecture_id,points,updated_at").eq("lecture_id", lecture.lecture_id).limit(1),
    ) as Json[];
    if (!rows.length) throw new HttpError(404, "Lecture summary not found");
    return json(rows[0]);
  }
  if ((m = path.match(/^\/lectures\/(\d+)\/questions$/)) && method === "GET") {
    const lecture = await visibleLecture(uid, positiveInt(m[1], "lecture_id"));
    const rows = must(
      await db.from("quiz_questions").select("*").eq("lecture_id", lecture.lecture_id).order("question_id"),
    ) as Json[];
    return json(rows.map(questionForStudent));
  }
  if ((m = path.match(/^\/lectures\/(\d+)\/flashcards$/)) && method === "GET") {
    const lecture = await visibleLecture(uid, positiveInt(m[1], "lecture_id"));
    return json(await studentFlashcards(uid, lecture.lecture_id as number));
  }
  if ((m = path.match(/^\/flashcards\/(\d+)\/reviews$/)) && method === "POST") {
    return json(await reviewFlashcard(uid, positiveInt(m[1], "card_id"), await jsonBody(req)), 201);
  }
  if (path === "/flashcards/due" && method === "GET") {
    const course = url.searchParams.get("course_id");
    const courseId = course === null ? null : positiveInt(course, "course_id");
    if (courseId !== null) await requireMember(uid, courseId);
    return json(await dueFlashcards(uid, courseId));
  }
  if ((m = path.match(/^\/lectures\/(\d+)\/flashcards$/)) && method === "POST") {
    return json(await makeFlashcards(await visibleLecture(uid, positiveInt(m[1], "lecture_id"))));
  }
  if (path === "/chat" && method === "POST") {
    const body = await req.json();
    const ref = `chat:${crypto.randomUUID()}`;
    await fairUse.charge(uid, [{ metric: "coach_messages", amount: 1 }], ref);
    const answer = await chat(uid, body).catch(async (error) => {
      await fairUse.release(uid, ref);
      throw error;
    });
    if (answer.source === "unavailable") await fairUse.release(uid, ref); // no answer, no charge
    return json(answer);
  }
  if (path === "/chat/transcribe" && method === "POST") {
    await fairUse.check(uid, "coach_messages"); // the question it turns into is charged by /chat
    return json(await transcribeQuestion(req, uid, url));
  }
  if (path === "/quiz-questions" && method === "GET") return json(await quizQuestions(uid, url.searchParams));
  if (path === "/quiz-attempts" && method === "POST") return json(await recordAttempt(uid, await req.json()), 201);
  if (path === "/quiz-results" && method === "POST") return json(await saveQuizResult(uid, await jsonBody(req)), 201);
  if (path === "/quiz-results" && method === "GET") {
    const rawCourse = url.searchParams.get("course_id");
    const courseId = rawCourse === null ? null : positiveInt(rawCourse, "course_id");
    return json(await quizHistory(uid, courseId, checkedQuiz(() => historyLimit(url.searchParams.get("limit")))));
  }
  if ((m = path.match(/^\/quiz-questions\/(\d+)\/explanations$/)) && method === "POST") {
    const questionId = positiveInt(m[1], "question_id");
    const body = await req.json().catch(() => ({}));
    return await preferenceCall(() => prefs.explainAnswer(preferenceStore, explanationLlm, uid, questionId, body));
  }
  if (path === "/explanation-preferences" && method === "POST") {
    const body = await req.json();
    return await preferenceCall(() => prefs.recordPreference(preferenceStore, uid, body), 201);
  }
  if (path === "/explanation-preferences" && method === "GET") {
    return await preferenceCall(() => prefs.preferenceSummary(preferenceStore, uid));
  }
  if (path === "/mastery" && method === "GET") {
    const courseId = positiveInt(url.searchParams.get("course_id"), "course_id");
    await requireMember(uid, courseId);
    const topics = (await courseTopics(courseId)).map((t) => t.topic_id);
    return json(must(
      await db.from("topic_mastery").select("topic_id,mastery,updated_at").eq("user_id", uid).in("topic_id", topics)
        .order("topic_id"),
    ));
  }
  if (path === "/study-plan/week" && method === "GET") return json(await weekPlan(uid));
  if (path === "/study-plan" && method === "GET") {
    const courseId = positiveInt(url.searchParams.get("course_id"), "course_id");
    await requireMember(uid, courseId);
    const topics = (await courseTopics(courseId)).map((t) => t.topic_id);
    return json(must(
      await db.from("study_plan_items").select("topic_id,position,action,minutes,mastery,updated_at").eq("user_id", uid)
        .in("topic_id", topics).order("position").order("topic_id"),
    ));
  }
  if (path === "/me" && method === "GET") return json(await profile(uid));
  if (path === "/me" && method === "PATCH") return json(await updateProfile(uid, await jsonBody(req)));
  if (path === "/me" && method === "DELETE") return json(await deleteMe(uid, await jsonBody(req)));
  if (path === "/exam-dates" && method === "GET") return json(await examDates(uid, studyToday()));
  if ((m = path.match(/^\/exam-dates\/(\d+)$/)) && method === "PUT") {
    return json(await setExamDate(uid, positiveInt(m[1], "course_id"), await jsonBody(req)));
  }
  if ((m = path.match(/^\/exam-dates\/(\d+)$/)) && method === "DELETE") {
    return json(await clearExamDate(uid, positiveInt(m[1], "course_id")));
  }
  if (path === "/study-sessions" && method === "POST") {
    return json(await addStudySession(uid, await jsonBody(req)), 201);
  }
  if (path === "/study-sessions" && method === "DELETE") return json(await removeStudySession(uid, url.searchParams));
  if (path === "/notifications" && method === "GET") return json(await listNotifications(uid, url.searchParams));
  if (path === "/notifications/read" && method === "POST") {
    return json(await markNotificationsRead(uid, await optionalJsonBody(req)));
  }
  throw new HttpError(404, "Not found");
}

Deno.serve(async (req) => {
  try {
    return await llmContext.run({ feature: "request" }, () => route(req));
  } catch (error) {
    if (error instanceof HttpError) return json({ detail: error.message }, error.status);
    if (error instanceof UsageLimitError) return json({ detail: error.message, ...error.body }, error.status);
    if (error instanceof uploads.UploadError) return json({ detail: error.message }, error.status);
    console.error(error);
    return json({ detail: "Internal error" }, 500);
  }
});
