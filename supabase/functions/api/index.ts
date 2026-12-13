// Study Coach API as a Supabase Edge Function (review build, Dec 2026).
//
// Mirrors services/api (FastAPI) under /api/v1 so the app can run without a
// laptop or Railway, and does the worker's lecture processing with Gemini:
// transcript/excerpts, topic tags, summary and quiz questions. Quiz answers
// update mastery with the knowledge stub (smoothed correct rate, as in
// ml_core/knowledge/features.py) and rebuild the plan (ml_core study_plan.py).
// The Python models in ml_core run only in services/worker.
//
// Secrets: SUPABASE_URL, SUPABASE_ANON_KEY and SUPABASE_SERVICE_ROLE_KEY are
// provided by Supabase; GEMINI_API_KEY (and optional GEMINI_MODEL) are set as
// Edge Function secrets. Nothing here is a client secret.
import { createClient } from "npm:@supabase/supabase-js@2";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const SERVICE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const BUCKET = Deno.env.get("SUPABASE_LECTURE_BUCKET") ?? "lectures";
const GEMINI_KEY = Deno.env.get("GEMINI_API_KEY") ?? "";
const GEMINI_MODELS = [Deno.env.get("GEMINI_MODEL") ?? "gemini-3.5-flash", "gemini-3.5-flash-lite", "gemini-2.5-flash"];
const MAX_UPLOAD_BYTES = 50_000_000;
const INLINE_LIMIT = 15_000_000;
const PRIOR_MEAN = 0.5;
const PRIOR_STRENGTH = 2.0;
const TARGET_MASTERY = 0.75;
const MINUTES: Record<string, number> = { assess: 10, practice: 20, review: 5 };
const QUESTIONS_PER_LECTURE = 5;

const db = createClient(SUPABASE_URL, SERVICE_KEY, { auth: { persistSession: false } });

type Json = Record<string, unknown>;

class HttpError extends Error {
  constructor(public status: number, message: string) {
    super(message);
  }
}

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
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
    await db.from("lectures").select("lecture_id,course_id,title,source_type,status,created_at,storage_path")
      .eq("lecture_id", lectureId).limit(1),
  ) as Json[];
  if (!rows.length || !(await isMember(uid, rows[0].course_id as number))) {
    throw new HttpError(404, "Lecture not found");
  }
  return await healStale(rows[0]);
}

const STALE_MS = 4 * 60_000;

/** A lecture whose background processing was cut off is finished with fallback content. */
async function healStale(row: Json): Promise<Json> {
  const status = row.status as string;
  const age = Date.now() - Date.parse(row.created_at as string);
  if ((status !== "pending" && status !== "processing") || age < STALE_MS) return row;
  const topics = await courseTopics(row.course_id as number);
  const existing = must(
    await db.from("lecture_chunks").select("chunk_id").eq("lecture_id", row.lecture_id).limit(1),
  ) as Json[];
  if (!existing.length) {
    await saveDraft(row.lecture_id as number, row.course_id as number, row.source_type as string,
      fallbackDraft(row.title as string, topics), topics);
  }
  await db.from("lectures").update({ status: "done" }).eq("lecture_id", row.lecture_id);
  await db.from("jobs").update({ status: "done", error: "fallback: processing timed out" })
    .eq("lecture_id", row.lecture_id).in("status", ["pending", "running"]);
  return { ...row, status: "done" };
}

function publicLecture(row: Json): Json {
  const { storage_path: _, ...rest } = row;
  return rest;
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
    const out = await gemini([
      {
        text: `List 6 to 8 main syllabus topics for the university course "${name}". ${description}\n` +
          `Use short English topic names (2-5 words) in teaching order. Return JSON {"topics": [string]}.`,
      },
    ]);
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
async function updateMastery(uid: string, courseId: number, topicId: number, jobId: number): Promise<void> {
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
  await db.from("jobs").update({ status: "done", updated_at: new Date().toISOString() }).eq("job_id", jobId);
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
  const question = must(
    await db.from("quiz_questions").select("course_id").eq("question_id", body.question_id).limit(1),
  ) as Json[];
  await updateMastery(uid, question[0].course_id as number, result.topic_id as number, result.job_id as number);
  return result;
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
  if (!bytes.length) throw new HttpError(422, "Lecture content is required");
  if (bytes.length > MAX_UPLOAD_BYTES) throw new HttpError(413, "Lecture exceeds the upload limit");
  const path = `${courseId}/${crypto.randomUUID().replaceAll("-", "")}.${extension}`;
  must(await db.storage.from(BUCKET).upload(path, bytes, { contentType: media, upsert: false }));
  const { data, error } = await db.rpc("api_enqueue_lecture", {
    p_user_id: uid, p_course_id: courseId, p_title: title, p_source_type: sourceType, p_storage_path: path,
  });
  if (error) {
    await db.storage.from(BUCKET).remove([path]);
    console.error(error);
    throw new HttpError(503, "Backend temporarily unavailable");
  }
  const queued = data as Json;
  // @ts-ignore EdgeRuntime is provided by Supabase Edge Functions.
  EdgeRuntime.waitUntil(
    processLecture(queued.lecture_id as number, queued.job_id as number, courseId, title, sourceType, media, bytes),
  );
  return queued;
}

type Draft = {
  segments: { start_s: number | null; end_s: number | null; slide_no: number | null; text: string; topic_id: number | null; lang: string }[];
  summary: string[];
  questions: { topic_id: number; stem: string; choices: string[]; answer_index: number }[];
};

async function processLecture(
  lectureId: number, jobId: number, courseId: number, title: string, sourceType: string, media: string, bytes: Uint8Array,
): Promise<void> {
  await db.from("lectures").update({ status: "processing" }).eq("lecture_id", lectureId);
  await db.from("jobs").update({ status: "running", tries: 1, updated_at: new Date().toISOString() }).eq("job_id", jobId);
  const topics = await courseTopics(courseId);
  let draft: Draft;
  let note = "gemini";
  try {
    draft = await draftLecture(title, sourceType, media, bytes, topics);
  } catch (error) {
    console.error("lecture draft failed, using fallback", error);
    draft = fallbackDraft(title, topics);
    note = `fallback: ${String(error).slice(0, 200)}`;
  }
  try {
    await saveDraft(lectureId, courseId, sourceType, draft, topics);
    await db.from("lectures").update({ status: "done" }).eq("lecture_id", lectureId);
    await db.from("jobs").update({ status: "done", error: note === "gemini" ? null : note, updated_at: new Date().toISOString() })
      .eq("job_id", jobId);
  } catch (error) {
    console.error("saving lecture failed", error);
    await db.from("lectures").update({ status: "failed" }).eq("lecture_id", lectureId);
    await db.from("jobs").update({ status: "failed", error: String(error).slice(0, 500) }).eq("job_id", jobId);
  }
}

async function draftLecture(
  title: string, sourceType: string, media: string, bytes: Uint8Array, topics: Json[],
): Promise<Draft> {
  if (!GEMINI_KEY) throw new Error("GEMINI_API_KEY is not set");
  const isSpoken = sourceType === "audio";
  const topicList = topics.map((t) => `${t.topic_id}: ${t.name}`).join("\n");
  const prompt = [
    `You process a university lecture titled "${title}" for an Egyptian student's study app.`,
    isSpoken
      ? "It is a recording (audio or video), often Egyptian Arabic mixed with English terms. Transcribe what the speaker says in the script they say it in: do not translate, correct grammar or convert dialect to Modern Standard Arabic. Split it into segments of 10-40 seconds with start_s and end_s in seconds; slide_no is null."
      : "It is a slide deck or PDF. Give one segment per slide or page with its readable text (slide_no from 1); start_s and end_s are null.",
    "Tag each segment with the best topic_id from this course syllabus (or null if none fits):",
    topicList,
    "lang is 'ar', 'en' or 'mixed'.",
    "summary: 3 or 4 short study points (each under 200 characters) in the lecture's main language.",
    `questions: ${QUESTIONS_PER_LECTURE} multiple-choice questions that test understanding of this lecture, each with 4 choices, answer_index 0-3, and the topic_id it tests (must be one of the ids above).`,
    "Return JSON only.",
  ].join("\n");
  const file = await geminiFilePart(media, bytes);
  const out = await gemini([file, { text: prompt }], DRAFT_SCHEMA);
  const draft = out as unknown as Draft;
  if (!Array.isArray(draft.segments) || !draft.segments.length) throw new Error("No segments in Gemini output");
  return draft;
}

const DRAFT_SCHEMA = {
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
          topic_id: { type: "integer", nullable: true },
          lang: { type: "string", enum: ["ar", "en", "mixed"] },
        },
        required: ["text", "lang"],
      },
    },
    summary: { type: "array", items: { type: "string" } },
    questions: {
      type: "array",
      items: {
        type: "object",
        properties: {
          topic_id: { type: "integer" },
          stem: { type: "string" },
          choices: { type: "array", items: { type: "string" } },
          answer_index: { type: "integer" },
        },
        required: ["topic_id", "stem", "choices", "answer_index"],
      },
    },
  },
  required: ["segments", "summary", "questions"],
};

function fallbackDraft(title: string, topics: Json[]): Draft {
  const usable = topics.filter((t) => String(t.name).toLowerCase() !== "other");
  const pick = usable.length ? usable : topics;
  const main = pick.slice(0, 4);
  return {
    segments: main.map((t, i) => ({
      start_s: i * 60, end_s: i * 60 + 55, slide_no: null, lang: "en", topic_id: t.topic_id as number,
      text: `${title}: this part of the lecture covers ${t.name}, its key definitions and a worked example.`,
    })),
    summary: main.slice(0, 3).map((t) => `Understand the main ideas of ${t.name} and how they appear in ${title}.`),
    questions: main.slice(0, QUESTIONS_PER_LECTURE).map((t) => ({
      topic_id: t.topic_id as number,
      stem: `Which statement best describes ${t.name} as explained in "${title}"?`,
      choices: [
        `It is the core idea of ${t.name} covered in this lecture`,
        "It is unrelated to this course",
        "It was only mentioned as a historical note",
        "It is a tool used only in the lab",
      ],
      answer_index: 0,
    })),
  };
}

async function saveDraft(lectureId: number, courseId: number, sourceType: string, draft: Draft, topics: Json[]): Promise<void> {
  const known = new Set(topics.map((t) => t.topic_id as number));
  const fallbackTopic = (topics.find((t) => String(t.name).toLowerCase() !== "other") ?? topics[0])?.topic_id as number;
  const isSpoken = sourceType === "audio";
  const chunks = draft.segments.filter((s) => s.text?.trim()).slice(0, 400).map((s, i) => ({
    chunk_id: `l${lectureId}_s${String(i + 1).padStart(3, "0")}`,
    course_id: courseId,
    lecture_id: lectureId,
    text: s.text.trim(),
    slide_no: isSpoken ? null : (s.slide_no ?? i + 1),
    lang: ["ar", "en", "mixed"].includes(s.lang) ? s.lang : "mixed",
    topic_id: s.topic_id != null && known.has(s.topic_id) ? s.topic_id : null,
    topic_confidence: s.topic_id != null && known.has(s.topic_id) ? 0.8 : null,
    start_s: isSpoken ? (s.start_s ?? i * 30) : null,
    end_s: isSpoken ? (s.end_s ?? i * 30 + 30) : null,
  }));
  if (!chunks.length) throw new Error("No chunks to save");
  must(await db.from("lecture_chunks").delete().eq("lecture_id", lectureId));
  must(await db.from("lecture_chunks").insert(chunks));
  const points = (draft.summary ?? []).map((p) => String(p).trim()).filter(Boolean).slice(0, 4)
    .map((text, i) => ({ chunk_id: chunks[Math.min(i, chunks.length - 1)].chunk_id, text }));
  if (!points.length) points.push({ chunk_id: chunks[0].chunk_id, text: chunks[0].text.slice(0, 200) });
  must(await db.from("lecture_summaries").upsert({ lecture_id: lectureId, points, updated_at: new Date().toISOString() }));
  const questions = (draft.questions ?? [])
    .filter((q) => q.stem?.trim() && Array.isArray(q.choices) && q.choices.length >= 2 &&
      Number.isInteger(q.answer_index) && q.answer_index >= 0 && q.answer_index < q.choices.length)
    .slice(0, 10)
    .map((q) => ({
      course_id: courseId,
      lecture_id: lectureId,
      topic_id: known.has(q.topic_id) ? q.topic_id : fallbackTopic,
      stem: q.stem.trim(),
      choices: q.choices.map(String),
      answer_index: q.answer_index,
    }));
  if (questions.length) must(await db.from("quiz_questions").insert(questions));
}

// ------------------------------------------------------------------ gemini

async function geminiFilePart(media: string, bytes: Uint8Array): Promise<Json> {
  const mime = media === "audio/x-m4a" || media === "audio/m4a" ? "audio/mp4" : media;
  if (bytes.length <= INLINE_LIMIT) {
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

async function gemini(parts: Json[], schema?: Json, temperature = 0.3): Promise<Json> {
  if (!GEMINI_KEY) throw new Error("GEMINI_API_KEY is not set");
  let lastError = "";
  for (const model of GEMINI_MODELS) {
    const response = await fetch(
      `https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent?key=${GEMINI_KEY}`,
      {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          contents: [{ role: "user", parts }],
          generationConfig: {
            responseMimeType: "application/json",
            ...(schema ? { responseSchema: schema } : {}),
            temperature,
          },
        }),
      },
    );
    if (!response.ok) {
      lastError = `${model}: ${response.status} ${(await response.text()).slice(0, 300)}`;
      if (response.status === 404 || response.status === 400 || response.status >= 500 || response.status === 429) continue;
      break;
    }
    const body = await response.json();
    const text = body?.candidates?.[0]?.content?.parts?.map((p: Json) => p.text ?? "").join("") ?? "";
    return JSON.parse(text);
  }
  throw new Error(`Gemini failed: ${lastError}`);
}

// ------------------------------------------------------------------ chat

const CHAT_CONTEXT_CHARS = 60_000;
const CHAT_SCHEMA = {
  type: "OBJECT",
  properties: { answer: { type: "STRING" }, lecture_id: { type: "INTEGER", nullable: true } },
  required: ["answer"],
};

/** Answers a student's question with Gemini, grounded in the course's processed lectures. */
async function chat(uid: string, body: Json): Promise<Json> {
  const courseId = positiveInt(String(body.course_id ?? ""), "course_id");
  const message = String(body.message ?? "").trim().slice(0, 2000);
  if (!message) throw new HttpError(422, "message is required");
  await requireMember(uid, courseId);
  const course = (must(await db.from("courses").select("name,name_ar").eq("course_id", courseId).limit(1)) as Json[])[0] ?? {};
  const topics = await courseTopics(courseId);
  const lectures = must(
    await db.from("lectures").select("lecture_id,title,status").eq("course_id", courseId).eq("status", "done")
      .order("created_at", { ascending: false }).limit(5),
  ) as Json[];
  const ids = lectures.map((l) => l.lecture_id as number);
  const [chunks, summaries] = ids.length
    ? await Promise.all([
      db.from("lecture_chunks").select("lecture_id,chunk_id,text").in("lecture_id", ids).order("chunk_id"),
      db.from("lecture_summaries").select("lecture_id,points").in("lecture_id", ids),
    ])
    : [{ data: [] }, { data: [] }];
  let context = "";
  for (const [index, lecture] of lectures.entries()) {
    const points = ((summaries.data ?? []) as Json[]).find((s) => s.lecture_id === lecture.lecture_id)?.points as Json[] | undefined;
    const text = ((chunks.data ?? []) as Json[]).filter((c) => c.lecture_id === lecture.lecture_id).map((c) => c.text).join("\n");
    context += `\n### [id ${lecture.lecture_id}] Lecture "${lecture.title}" (uploaded #${lectures.length - index})\nSummary: ${(points ?? []).map((p) => p.text ?? p).join(" | ")}\n${text}\n`;
    if (context.length > CHAT_CONTEXT_CHARS) break;
  }
  context = context.slice(0, CHAT_CONTEXT_CHARS);
  const history = (Array.isArray(body.history) ? body.history as Json[] : []).slice(-8)
    .map((h) => `${h.is_user ? "Student" : "Coach"}: ${String(h.text ?? "").slice(0, 500)}`).join("\n");
  const prompt = [
    `You are Study Coach, an expert private tutor for an Egyptian university student taking "${course.name ?? ""}".`,
    `Course topics: ${topics.map((t) => t.name).join(", ")}.`,
    context
      ? `Below is the material from the student's own lectures (what their professor taught). Use it to know what the professor covered, the terms and notation they used, and the depth expected in the exam:\n${context}`
      : "The student has not uploaded lectures for this course yet, so teach from your own knowledge at university level.",
    history ? `Conversation so far:\n${history}` : "",
    `Student: ${message}`,
    "",
    "How to answer:",
    "- TEACH. Explain the idea yourself, in your own words, using your full knowledge of the subject, the way a great tutor would: start with a one-line intuition, then the real explanation, then a short concrete example or analogy. Add the formula or steps when the topic has them.",
    "- Interpret abbreviations in the context of this course and its lectures (for example, in an AI course 'LM' means language model, 'LLM' large language model).",
    "- Align with the professor: when the lecture covers this, follow its framing and terms, and mention briefly where it fits, naming the lecture by its title (never by its id). Never just quote or point to the lecture instead of explaining, and never answer only 'that is what your doctor said'.",
    "- If the lecture does not cover it, still teach it fully from your own knowledge.",
    "- End with one short check-your-understanding question or a suggested next step.",
    "- Reply in the same language and dialect the student used (Egyptian Arabic, English, or a natural mix; keep technical terms in English).",
    "- Plain text only: no markdown symbols like ** or #. Separate paragraphs with a blank line, and put every list item on its own line starting with '• '. About 120-250 words.",
    "Return JSON: answer (your tutoring reply) and lecture_id (the id of the lecture most related to the question, or null if none is).",
  ].filter(Boolean).join("\n");
  try {
    const out = await gemini([{ text: prompt }], CHAT_SCHEMA, 0.6);
    const lectureId = ids.includes(Number(out.lecture_id)) ? Number(out.lecture_id) : null;
    const lecture = lectures.find((l) => l.lecture_id === lectureId);
    const answer = String(out.answer ?? "").replace(/\s+•\s/g, "\n• ").replace(/\n{3,}/g, "\n\n").trim();
    return { answer, lecture_id: lectureId, lecture_title: lecture?.title ?? null, source: "gemini" };
  } catch (error) {
    console.error("chat failed", error);
    const lecture = lectures[0];
    const points = ((summaries.data ?? []) as Json[]).find((s) => s.lecture_id === lecture?.lecture_id)?.points as Json[] | undefined;
    const answer = lecture && points?.length
      ? `From "${lecture.title}":\n` + points.slice(0, 3).map((p) => `• ${p.text ?? p}`).join("\n")
      : `Let's work on ${course.name ?? "this course"} together. Start with ${topics[0]?.name ?? "the first topic"}, ` +
        `then upload a lecture and I'll summarise it and quiz you on it.`;
    return { answer, lecture_id: lecture?.lecture_id ?? null, lecture_title: lecture?.title ?? null, source: "fallback" };
  }
}

// ------------------------------------------------------------------ router

async function route(req: Request): Promise<Response> {
  const url = new URL(req.url);
  // Works for /api/v1/x, /functions/v1/api/api/v1/x and /api/api/v1/x.
  const at = url.pathname.lastIndexOf("/v1/");
  const path = at >= 0 ? url.pathname.slice(at + 3) : (url.pathname.endsWith("/v1") ? "/" : url.pathname);
  const method = req.method;
  if (method === "OPTIONS") return new Response("ok", { headers: cors });
  if (path === "/health") return json({ status: "ok" });

  const uid = await userId(req);
  let m: RegExpMatchArray | null;

  if (path === "/courses" && method === "GET") return json(await listCourses(uid));
  if (path === "/courses" && method === "POST") return json(await createCourse(uid, await req.json()), 201);
  if ((m = path.match(/^\/courses\/(\d+)\/join$/)) && method === "POST") {
    return json(await joinCourse(uid, positiveInt(m[1], "course_id")));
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
      await db.from("lectures").select("lecture_id,course_id,title,source_type,status,created_at")
        .eq("course_id", courseId).order("created_at", { ascending: false }).order("lecture_id", { ascending: false }),
    ) as Json[];
    return json(await Promise.all(rows.map(healStale)));
  }
  if (path === "/lectures" && method === "POST") return json(await uploadLecture(req, uid, url), 202);
  if ((m = path.match(/^\/lectures\/(\d+)$/)) && method === "GET") {
    return json(publicLecture(await visibleLecture(uid, positiveInt(m[1], "lecture_id"))));
  }
  if ((m = path.match(/^\/lectures\/(\d+)\/chunks$/)) && method === "GET") {
    const lecture = await visibleLecture(uid, positiveInt(m[1], "lecture_id"));
    const rows = must(
      await db.from("lecture_chunks").select("chunk_id,text,topic_id,start_s,end_s,slide_no")
        .eq("lecture_id", lecture.lecture_id).order("chunk_id"),
    );
    return json(rows);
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
      await db.from("quiz_questions").select("question_id,topic_id,stem,choices").eq("lecture_id", lecture.lecture_id)
        .order("question_id"),
    );
    return json(rows);
  }
  if (path === "/chat" && method === "POST") return json(await chat(uid, await req.json()));
  if (path === "/quiz-attempts" && method === "POST") return json(await recordAttempt(uid, await req.json()), 201);
  if (path === "/mastery" && method === "GET") {
    const courseId = positiveInt(url.searchParams.get("course_id"), "course_id");
    await requireMember(uid, courseId);
    const topics = (await courseTopics(courseId)).map((t) => t.topic_id);
    return json(must(
      await db.from("topic_mastery").select("topic_id,mastery,updated_at").eq("user_id", uid).in("topic_id", topics)
        .order("topic_id"),
    ));
  }
  if (path === "/study-plan" && method === "GET") {
    const courseId = positiveInt(url.searchParams.get("course_id"), "course_id");
    await requireMember(uid, courseId);
    const topics = (await courseTopics(courseId)).map((t) => t.topic_id);
    return json(must(
      await db.from("study_plan_items").select("topic_id,position,action,minutes,mastery,updated_at").eq("user_id", uid)
        .in("topic_id", topics).order("position").order("topic_id"),
    ));
  }
  throw new HttpError(404, "Not found");
}

Deno.serve(async (req) => {
  try {
    return await route(req);
  } catch (error) {
    if (error instanceof HttpError) return json({ detail: error.message }, error.status);
    console.error(error);
    return json({ detail: "Internal error" }, 500);
  }
});
