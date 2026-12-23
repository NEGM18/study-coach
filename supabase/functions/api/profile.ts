// Student profile, exam dates and study streak (gap F25): the rules, kept apart from the
// database calls in index.ts so they can be unit tested with `deno test`.
//
// A "day" is the student's local calendar day as YYYY-MM-DD in STUDY_TIME_ZONE
// (Africa/Cairo unless the Edge Function secret says otherwise). The streak counts
// consecutive days with study activity; it stays alive through today until the day ends.

export const DEFAULT_TIME_ZONE = "Africa/Cairo";
export const STREAK_LOOKBACK_DAYS = 400;
export const WEEK_DAYS = 7;
export const MAX_EXAM_DAYS_AHEAD = 730;
export const MAX_NAME_CHARS = 80;
export const MAX_SCHOOL_CHARS = 120;
export const MIN_DAILY_MINUTES = 10;
export const MAX_DAILY_MINUTES = 600;
export const MAX_SESSION_MINUTES = 600;
export const MAX_SOURCE_KEY_CHARS = 120;
export const SESSION_SOURCES = ["plan_task", "quiz", "lecture"] as const;
export const LOCALES = ["ar", "en"] as const;

type Body = Record<string, unknown>;

/** Bad input from the app; index.ts answers it with HTTP 422. */
export class InvalidInput extends Error {}

const DAY_PATTERN = /^(\d{4})-(\d{2})-(\d{2})$/;

/** The calendar day of [at] in [timeZone], as YYYY-MM-DD. */
export function localDay(at: Date, timeZone: string = DEFAULT_TIME_ZONE): string {
  const parts = new Intl.DateTimeFormat("en-CA", {
    timeZone,
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
  }).formatToParts(at);
  const part = (type: string) => parts.find((p) => p.type === type)?.value ?? "";
  return `${part("year")}-${part("month")}-${part("day")}`;
}

/** Whether [timeZone] is a zone this runtime knows. */
export function isTimeZone(timeZone: string): boolean {
  try {
    new Intl.DateTimeFormat("en-CA", { timeZone });
    return true;
  } catch {
    return false;
  }
}

function dayToUtc(day: string): number | null {
  const match = DAY_PATTERN.exec(day);
  if (!match) return null;
  const [year, month, date] = [Number(match[1]), Number(match[2]), Number(match[3])];
  const utc = Date.UTC(year, month - 1, date);
  const back = new Date(utc);
  // Rejects 2026-02-30 and the like, which Date.UTC would roll over.
  if (back.getUTCFullYear() !== year || back.getUTCMonth() !== month - 1 || back.getUTCDate() !== date) {
    return null;
  }
  return utc;
}

/** [day] moved by [days] calendar days. */
export function addDays(day: string, days: number): string {
  const utc = dayToUtc(day);
  if (utc === null) throw new InvalidInput(`Invalid day ${day}`);
  return new Date(utc + days * 86_400_000).toISOString().slice(0, 10);
}

/** Whole days from [from] to [to]; negative when [to] is earlier. */
export function daysBetween(from: string, to: string): number {
  const a = dayToUtc(from);
  const b = dayToUtc(to);
  if (a === null || b === null) throw new InvalidInput("Invalid day");
  return Math.round((b - a) / 86_400_000);
}

export interface Streak {
  streak_days: number;
  studied_today: boolean;
}

/**
 * Consecutive study days ending today, or ending yesterday when the student hasn't
 * studied yet today (the streak isn't lost until the day is over).
 */
export function streakFrom(days: Iterable<string>, today: string): Streak {
  const studied = new Set(days);
  const studiedToday = studied.has(today);
  let day = studiedToday ? today : addDays(today, -1);
  let count = 0;
  while (studied.has(day)) {
    count += 1;
    day = addDays(day, -1);
  }
  return { streak_days: count, studied_today: studiedToday };
}

/** Minutes studied on each of the last 7 days, oldest first; the last entry is today. */
export function weeklyMinutes(rows: { studied_on: string; minutes: number }[], today: string): number[] {
  const week = Array.from({ length: WEEK_DAYS }, (_, i) => addDays(today, i - (WEEK_DAYS - 1)));
  const totals = new Map(week.map((day) => [day, 0]));
  for (const row of rows) {
    if (totals.has(row.studied_on)) {
      totals.set(row.studied_on, (totals.get(row.studied_on) ?? 0) + Math.max(0, Math.round(row.minutes)));
    }
  }
  return week.map((day) => totals.get(day) ?? 0);
}

/**
 * An exam date sent by the app: a real calendar day, no earlier than yesterday (time
 * zone slack) and at most two years ahead.
 */
export function parseExamDate(value: unknown, today: string): string {
  if (typeof value !== "string" || dayToUtc(value) === null) {
    throw new InvalidInput("exam_on must be a date like 2027-01-15");
  }
  const ahead = daysBetween(today, value);
  if (ahead < -1) throw new InvalidInput("exam_on is in the past");
  if (ahead > MAX_EXAM_DAYS_AHEAD) throw new InvalidInput("exam_on is too far ahead");
  return value;
}

function onlyKeys(body: Body, allowed: string[]): void {
  if (body === null || typeof body !== "object" || Array.isArray(body)) {
    throw new InvalidInput("Body must be a JSON object");
  }
  for (const key of Object.keys(body)) {
    if (!allowed.includes(key)) throw new InvalidInput(`Unknown field ${key}`);
  }
}

function wholeNumber(value: unknown, name: string, min: number, max: number): number {
  if (typeof value !== "number" || !Number.isInteger(value) || value < min || value > max) {
    throw new InvalidInput(`${name} must be a whole number from ${min} to ${max}`);
  }
  return value;
}

export interface ProfilePatch {
  display_name?: string;
  locale?: string;
  daily_minutes?: number;
  university?: string;
  faculty?: string;
}

/** The fields a student may change on their own profile. */
export function cleanProfilePatch(body: Body): ProfilePatch {
  onlyKeys(body, ["display_name", "locale", "daily_minutes", "university", "faculty"]);
  const patch: ProfilePatch = {};
  if ("display_name" in body) {
    const name = typeof body.display_name === "string" ? body.display_name.trim().replace(/\s+/g, " ") : null;
    if (name === null || name.length > MAX_NAME_CHARS) {
      throw new InvalidInput(`display_name must be text of at most ${MAX_NAME_CHARS} characters`);
    }
    patch.display_name = name;
  }
  if ("locale" in body) {
    if (!LOCALES.includes(body.locale as typeof LOCALES[number])) throw new InvalidInput("locale must be ar or en");
    patch.locale = body.locale as string;
  }
  if ("daily_minutes" in body) {
    patch.daily_minutes = wholeNumber(body.daily_minutes, "daily_minutes", MIN_DAILY_MINUTES, MAX_DAILY_MINUTES);
  }
  for (const key of ["university", "faculty"] as const) {
    if (!(key in body)) continue;
    const text = typeof body[key] === "string" ? (body[key] as string).trim().replace(/\s+/g, " ") : null;
    if (text === null || text.length > MAX_SCHOOL_CHARS) {
      throw new InvalidInput(`${key} must be text of at most ${MAX_SCHOOL_CHARS} characters`);
    }
    patch[key] = text;
  }
  if (!Object.keys(patch).length) throw new InvalidInput("Nothing to change");
  return patch;
}

export interface StudySessionInput {
  source: string;
  source_key: string;
  course_id: number | null;
  minutes: number;
}

function sourceKey(value: unknown): string {
  const key = typeof value === "string" ? value.trim() : "";
  if (!key || key.length > MAX_SOURCE_KEY_CHARS) {
    throw new InvalidInput(`source_key must be 1 to ${MAX_SOURCE_KEY_CHARS} characters`);
  }
  return key;
}

function source(value: unknown): string {
  if (!SESSION_SOURCES.includes(value as typeof SESSION_SOURCES[number])) {
    throw new InvalidInput(`source must be one of ${SESSION_SOURCES.join(", ")}`);
  }
  return value as string;
}

/** One thing studied today: a checked plan task, a finished quiz or a read lecture. */
export function cleanStudySession(body: Body): StudySessionInput {
  onlyKeys(body, ["source", "source_key", "course_id", "minutes"]);
  const courseId = body.course_id ?? null;
  return {
    source: source(body.source),
    source_key: sourceKey(body.source_key),
    course_id: courseId === null ? null : wholeNumber(courseId, "course_id", 1, 2_147_483_647),
    minutes: body.minutes === undefined ? 0 : wholeNumber(body.minutes, "minutes", 0, MAX_SESSION_MINUTES),
  };
}

/** The study session to remove, from the query string (a plan task unchecked today). */
export function studySessionKey(params: URLSearchParams): { source: string; source_key: string } {
  return { source: source(params.get("source")), source_key: sourceKey(params.get("source_key")) };
}
