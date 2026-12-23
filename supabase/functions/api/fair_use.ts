// Fair-use limits and LLM cost tracking per student (deliverable 7).
//
// Every student is on a plan from fair_use.json (the default plan unless
// public.student_plans names another). Each plan caps three things per period
// (a calendar month in Cairo): lecture minutes processed, quiz generations
// (each processed lecture writes its summary, quiz and flashcards; rewriting a
// deck counts too) and coach messages. Usage is counted in public.usage_events
// by public.api_use_quota, which checks and records in one locked step so two
// uploads at once can't both slip past a limit.
//
// A lecture is charged once, to the student whose upload starts processing.
// A lecture served from a classmate's copy (shared class processing) starts no
// processing, so it must not call charge().
//
// Billing is not built: plans are assigned by hand (service role) until it is.
import { AsyncLocalStorage } from "node:async_hooks";
import type { SupabaseClient } from "npm:@supabase/supabase-js@2";
import rawConfig from "./fair_use.json" with { type: "json" };

type Json = Record<string, unknown>;

export const METRICS = ["lecture_minutes", "quiz_generations", "coach_messages"] as const;
export type Metric = typeof METRICS[number];

export type Plan = { id: string; price_egp: number; limits: Record<Metric, number | null> };
export type FairUseConfig = {
  time_zone: string;
  default_plan: string;
  plans: Record<string, Plan>;
  audio_bytes_per_minute_estimate: number;
  min_lecture_minutes: number;
};
export type Period = { start: string; resetsOn: string };
export type Charge = { metric: Metric; amount: number };
export type UsageRow = { metric: string; amount: number | string };

/** Reads and checks fair_use.json; throws on a config that would make limits meaningless. */
export function parseConfig(raw: unknown): FairUseConfig {
  const cfg = raw as Json;
  if (cfg.period !== "month") throw new Error("fair_use: only a monthly period is supported");
  const timeZone = String(cfg.time_zone ?? "");
  new Intl.DateTimeFormat("en", { timeZone }); // throws on an unknown zone
  const rawPlans = (cfg.plans ?? {}) as Record<string, Json>;
  const plans: Record<string, Plan> = {};
  for (const [id, p] of Object.entries(rawPlans)) {
    const limits = (p.limits ?? {}) as Json;
    const parsed = {} as Record<Metric, number | null>;
    for (const metric of METRICS) {
      const value = limits[metric];
      if (value === null || value === undefined) parsed[metric] = null;
      else if (typeof value === "number" && Number.isFinite(value) && value >= 0) parsed[metric] = value;
      else throw new Error(`fair_use: plan ${id} has an invalid ${metric} limit`);
    }
    plans[id] = { id, price_egp: Number(p.price_egp ?? 0), limits: parsed };
  }
  const defaultPlan = String(cfg.default_plan ?? "");
  if (!plans[defaultPlan]) throw new Error(`fair_use: default plan ${defaultPlan} is not defined`);
  const bytesPerMinute = Number(cfg.audio_bytes_per_minute_estimate);
  const minMinutes = Number(cfg.min_lecture_minutes);
  if (!(bytesPerMinute > 0) || !(minMinutes > 0)) throw new Error("fair_use: invalid audio estimate settings");
  return {
    time_zone: timeZone,
    default_plan: defaultPlan,
    plans,
    audio_bytes_per_minute_estimate: bytesPerMinute,
    min_lecture_minutes: minMinutes,
  };
}

export function planFor(cfg: FairUseConfig, planId: string | null | undefined): Plan {
  if (planId && cfg.plans[planId]) return cfg.plans[planId];
  if (planId) console.warn(`fair_use: unknown plan ${planId}, using ${cfg.default_plan}`);
  return cfg.plans[cfg.default_plan];
}

/** The calendar month that holds `at` in the config's time zone, as YYYY-MM-DD dates. */
export function periodOf(at: Date, timeZone: string): Period {
  const parts = new Intl.DateTimeFormat("en-CA", { timeZone, year: "numeric", month: "2-digit" }).formatToParts(at);
  const year = Number(parts.find((p) => p.type === "year")!.value);
  const month = Number(parts.find((p) => p.type === "month")!.value);
  const next = month === 12 ? { y: year + 1, m: 1 } : { y: year, m: month + 1 };
  const date = (y: number, m: number) => `${y}-${String(m).padStart(2, "0")}-01`;
  return { start: date(year, month), resetsOn: date(next.y, next.m) };
}

/** Whole minutes charged for a recording: from its header when known, else estimated from its size. */
export function lectureMinutes(cfg: FairUseConfig, seconds: number | null, bytes: number): number {
  const minutes = seconds !== null && Number.isFinite(seconds) && seconds > 0
    ? seconds / 60
    : bytes / cfg.audio_bytes_per_minute_estimate;
  return Math.max(cfg.min_lecture_minutes, Math.ceil(minutes));
}

/** What an upload costs: every lecture is one quiz generation; recordings also cost their minutes. */
export function uploadCharges(cfg: FairUseConfig, sourceType: string, seconds: number | null, bytes: number): Charge[] {
  const charges: Charge[] = [{ metric: "quiz_generations", amount: 1 }];
  if (sourceType === "audio") charges.unshift({ metric: "lecture_minutes", amount: lectureMinutes(cfg, seconds, bytes) });
  return charges;
}

export function summarize(plan: Plan, period: Period, rows: UsageRow[]): Json {
  const used = new Map<string, number>();
  for (const row of rows) used.set(row.metric, (used.get(row.metric) ?? 0) + Number(row.amount));
  return {
    plan: plan.id,
    price_egp: plan.price_egp,
    period_start: period.start,
    resets_on: period.resetsOn,
    metrics: METRICS.map((metric) => {
      const limit = plan.limits[metric];
      const u = used.get(metric) ?? 0;
      return { metric, used: u, limit, remaining: limit === null ? null : Math.max(0, limit - u) };
    }),
  };
}

const METRIC_WORDS: Record<Metric, string> = {
  lecture_minutes: "lecture minutes",
  quiz_generations: "quiz and flashcard generations",
  coach_messages: "coach messages",
};

/** HTTP 429 with the numbers the app needs to explain it. */
export class UsageLimitError extends Error {
  status = 429;
  body: Json;
  constructor(plan: Plan, period: Period, metric: Metric, used: number, requested: number) {
    const limit = plan.limits[metric] ?? 0;
    super(`You have used this month's ${METRIC_WORDS[metric]} (${used} of ${limit}). They reset on ${period.resetsOn}.`);
    this.body = {
      code: "usage_limit_reached",
      metric,
      used,
      limit,
      requested,
      remaining: Math.max(0, limit - used),
      plan: plan.id,
      resets_on: period.resetsOn,
    };
  }
}

export interface UsageStore {
  planId(uid: string): Promise<string | null>;
  consume(uid: string, charge: Charge, limit: number | null, periodStart: string, ref: string): Promise<{ allowed: boolean; used: number }>;
  release(uid: string, ref: string): Promise<void>;
  attachLecture(uid: string, ref: string, lectureId: number): Promise<void>;
  rows(uid: string, periodStart: string): Promise<UsageRow[]>;
  recordLlmCall(row: Json): Promise<void>;
}

export class FairUse {
  constructor(
    private cfg: FairUseConfig,
    private store: UsageStore,
    private clock: () => Date = () => new Date(),
  ) {}

  period(): Period {
    return periodOf(this.clock(), this.cfg.time_zone);
  }

  async plan(uid: string): Promise<Plan> {
    return planFor(this.cfg, await this.store.planId(uid));
  }

  /** Records all `charges` under `ref`, or none: throws UsageLimitError when one would pass its limit. */
  async charge(uid: string, charges: Charge[], ref: string): Promise<void> {
    const plan = await this.plan(uid);
    const period = this.period();
    for (const c of charges) {
      const result = await this.store.consume(uid, c, plan.limits[c.metric], period.start, ref);
      if (!result.allowed) {
        await this.store.release(uid, ref);
        throw new UsageLimitError(plan, period, c.metric, result.used, c.amount);
      }
    }
  }

  /** Throws UsageLimitError when less than `amount` of `metric` is left, without recording anything. */
  async check(uid: string, metric: Metric, amount = 1): Promise<void> {
    const plan = await this.plan(uid);
    const limit = plan.limits[metric];
    if (limit === null) return;
    const period = this.period();
    const used = (await this.store.rows(uid, period.start))
      .filter((r) => r.metric === metric).reduce((s, r) => s + Number(r.amount), 0);
    if (used + amount > limit) throw new UsageLimitError(plan, period, metric, used, amount);
  }

  release(uid: string, ref: string): Promise<void> {
    return this.store.release(uid, ref);
  }

  attachLecture(uid: string, ref: string, lectureId: number): Promise<void> {
    return this.store.attachLecture(uid, ref, lectureId);
  }

  async summary(uid: string): Promise<Json> {
    const period = this.period();
    return summarize(await this.plan(uid), period, await this.store.rows(uid, period.start));
  }
}

// ------------------------------------------------------------------ LLM cost tracking

/** Who a Gemini call is for: set around each request and each lecture job. */
export type LlmContext = { feature: string; userId?: string; lectureId?: number };
export const llmContext = new AsyncLocalStorage<LlmContext>();

/** "/lectures/12/flashcards" -> "lectures/:id/flashcards", so features group in the cost view. */
export function featureOf(path: string): string {
  return path.replace(/^\/+/, "").replace(/\/\d+(?=\/|$)/g, "/:id").slice(0, 60) || "root";
}

/** One public.llm_calls row from a Gemini response's usageMetadata; cost is priced in SQL (public.llm_prices). */
export function llmCallRow(model: string, body: Json, ctx: LlmContext | undefined): Json {
  const meta = (body?.usageMetadata ?? {}) as Json;
  const count = (v: unknown) => (Number.isFinite(Number(v)) && Number(v) > 0 ? Math.round(Number(v)) : 0);
  return {
    user_id: ctx?.userId ?? null,
    lecture_id: ctx?.lectureId ?? null,
    feature: (ctx?.feature ?? "unknown").slice(0, 60),
    model: model.slice(0, 80),
    input_tokens: count(meta.promptTokenCount),
    output_tokens: count(meta.candidatesTokenCount) + count(meta.thoughtsTokenCount),
  };
}

// ------------------------------------------------------------------ Supabase store

export function supabaseUsageStore(db: SupabaseClient): UsageStore {
  const fail = (what: string, error: { message: string } | null) => {
    if (error) {
      console.error(`fair_use: ${what}`, error);
      throw new Error(`fair_use: ${what} failed`);
    }
  };
  return {
    async planId(uid) {
      const { data, error } = await db.from("student_plans").select("plan_id").eq("user_id", uid).limit(1);
      fail("plan lookup", error);
      return (data?.[0]?.plan_id as string | undefined) ?? null;
    },
    async consume(uid, charge, limit, periodStart, ref) {
      const { data, error } = await db.rpc("api_use_quota", {
        p_user_id: uid, p_metric: charge.metric, p_amount: charge.amount, p_limit: limit,
        p_period_start: periodStart, p_ref: ref,
      });
      fail("quota", error);
      const out = data as Json;
      return { allowed: Boolean(out.allowed), used: Number(out.used) };
    },
    async release(uid, ref) {
      const { error } = await db.from("usage_events").delete().eq("user_id", uid).eq("ref", ref);
      fail("release", error);
    },
    async attachLecture(uid, ref, lectureId) {
      const { error } = await db.from("usage_events").update({ lecture_id: lectureId }).eq("user_id", uid).eq("ref", ref);
      if (error) console.error("fair_use: attach lecture", error); // bookkeeping only
    },
    async rows(uid, periodStart) {
      const { data, error } = await db.from("usage_events").select("metric,amount")
        .eq("user_id", uid).eq("period_start", periodStart);
      fail("usage read", error);
      return (data ?? []) as UsageRow[];
    },
    async recordLlmCall(row) {
      const { error } = await db.from("llm_calls").insert(row);
      if (error) console.error("fair_use: llm call not recorded", error); // never fails the request
    },
  };
}

export const FAIR_USE_CONFIG = parseConfig(rawConfig);
