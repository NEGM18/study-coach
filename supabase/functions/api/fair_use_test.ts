// deno test supabase/functions/api/fair_use_test.ts
import { assert, assertEquals, assertRejects, assertThrows } from "jsr:@std/assert@1";
import {
  type Charge,
  FAIR_USE_CONFIG,
  FairUse,
  featureOf,
  lectureMinutes,
  llmCallRow,
  llmContext,
  parseConfig,
  periodOf,
  planFor,
  uploadCharges,
  UsageLimitError,
  type UsageRow,
  type UsageStore,
} from "./fair_use.ts";

type Event = { uid: string; metric: string; amount: number; period: string; ref: string; lectureId?: number };

/** In-memory stand-in for public.usage_events and api_use_quota. */
function memoryStore(plans: Record<string, string> = {}) {
  const events: Event[] = [];
  const calls: Record<string, unknown>[] = [];
  const store: UsageStore = {
    planId: (uid) => Promise.resolve(plans[uid] ?? null),
    consume(uid: string, c: Charge, limit: number | null, period: string, ref: string) {
      const used = events.filter((e) => e.uid === uid && e.metric === c.metric && e.period === period)
        .reduce((s, e) => s + e.amount, 0);
      if (events.some((e) => e.uid === uid && e.metric === c.metric && e.ref === ref)) {
        return Promise.resolve({ allowed: true, used });
      }
      if (limit !== null && used + c.amount > limit) return Promise.resolve({ allowed: false, used });
      events.push({ uid, metric: c.metric, amount: c.amount, period, ref });
      return Promise.resolve({ allowed: true, used: used + c.amount });
    },
    release(uid, ref) {
      for (let i = events.length - 1; i >= 0; i--) if (events[i].uid === uid && events[i].ref === ref) events.splice(i, 1);
      return Promise.resolve();
    },
    attachLecture(uid, ref, lectureId) {
      for (const e of events) if (e.uid === uid && e.ref === ref) e.lectureId = lectureId;
      return Promise.resolve();
    },
    rows: (uid, period) =>
      Promise.resolve(events.filter((e) => e.uid === uid && e.period === period) as unknown as UsageRow[]),
    recordLlmCall(row) {
      calls.push(row);
      return Promise.resolve();
    },
  };
  return { store, events, calls };
}

const DEC_23 = () => new Date("2026-12-23T12:00:00Z");

const TEST_CONFIG = parseConfig({
  period: "month",
  time_zone: "Africa/Cairo",
  default_plan: "pilot",
  plans: {
    pilot: { price_egp: 0, limits: { lecture_minutes: 100, quiz_generations: 2, coach_messages: 3 } },
    tier_100: { price_egp: 100, limits: { lecture_minutes: 200, quiz_generations: null, coach_messages: 5 } },
  },
  audio_bytes_per_minute_estimate: 1000,
  min_lecture_minutes: 1,
});

Deno.test("the shipped config parses and its default plan has a limit for every metric", () => {
  const plan = planFor(FAIR_USE_CONFIG, null);
  assertEquals(plan.id, FAIR_USE_CONFIG.default_plan);
  for (const id of ["tier_100", "tier_200", "tier_300"]) assert(FAIR_USE_CONFIG.plans[id], id);
  assertEquals(FAIR_USE_CONFIG.plans.tier_200.price_egp, 200);
});

Deno.test("a bad config is refused", () => {
  const base = { period: "month", time_zone: "Africa/Cairo", audio_bytes_per_minute_estimate: 1, min_lecture_minutes: 1 };
  assertThrows(() => parseConfig({ ...base, default_plan: "x", plans: {} }));
  assertThrows(() =>
    parseConfig({ ...base, default_plan: "p", plans: { p: { limits: { coach_messages: -1 } } } })
  );
  assertThrows(() => parseConfig({ ...base, period: "week", default_plan: "p", plans: { p: { limits: {} } } }));
});

Deno.test("an unknown plan falls back to the default plan", () => {
  assertEquals(planFor(TEST_CONFIG, "tier_100").id, "tier_100");
  assertEquals(planFor(TEST_CONFIG, "gold").id, "pilot");
});

Deno.test("the period is the calendar month in Cairo", () => {
  assertEquals(periodOf(new Date("2026-12-23T12:00:00Z"), "Africa/Cairo"), { start: "2026-12-01", resetsOn: "2027-01-01" });
  // 23:30 UTC on Jan 31 is already Feb 1 in Cairo.
  assertEquals(periodOf(new Date("2027-01-31T23:30:00Z"), "Africa/Cairo").start, "2027-02-01");
});

Deno.test("recordings cost whole minutes, from the header or from the size", () => {
  assertEquals(lectureMinutes(TEST_CONFIG, 61, 0), 2);
  assertEquals(lectureMinutes(TEST_CONFIG, null, 5_500), 6);
  assertEquals(lectureMinutes(TEST_CONFIG, 5, 0), 1);
  assertEquals(uploadCharges(TEST_CONFIG, "audio", 600, 0), [
    { metric: "lecture_minutes", amount: 10 },
    { metric: "quiz_generations", amount: 1 },
  ]);
  assertEquals(uploadCharges(TEST_CONFIG, "slides", null, 9_999), [{ metric: "quiz_generations", amount: 1 }]);
});

Deno.test("charges stop at the limit with the numbers the app shows", async () => {
  const { store } = memoryStore();
  const fair = new FairUse(TEST_CONFIG, store, DEC_23);
  for (let i = 0; i < 3; i++) await fair.charge("u1", [{ metric: "coach_messages", amount: 1 }], `chat:${i}`);
  const error = await assertRejects(
    () => fair.charge("u1", [{ metric: "coach_messages", amount: 1 }], "chat:4"),
    UsageLimitError,
  );
  assertEquals(error.status, 429);
  assertEquals(error.body.code, "usage_limit_reached");
  assertEquals(error.body.metric, "coach_messages");
  assertEquals(error.body.used, 3);
  assertEquals(error.body.limit, 3);
  assertEquals(error.body.resets_on, "2027-01-01");
  // Another student is unaffected.
  await fair.charge("u2", [{ metric: "coach_messages", amount: 1 }], "chat:x");
});

Deno.test("an upload is charged all or nothing", async () => {
  const { store, events } = memoryStore();
  const fair = new FairUse(TEST_CONFIG, store, DEC_23);
  await fair.charge("u1", [{ metric: "lecture_minutes", amount: 90 }, { metric: "quiz_generations", amount: 1 }], "a");
  // 20 more minutes would pass 100: nothing of this upload is recorded.
  await assertRejects(
    () => fair.charge("u1", [{ metric: "lecture_minutes", amount: 20 }, { metric: "quiz_generations", amount: 1 }], "b"),
    UsageLimitError,
  );
  assertEquals(events.map((e) => e.ref), ["a", "a"]);
  // Minutes fit but generations don't: the minutes charged first are refunded.
  await fair.charge("u1", [{ metric: "quiz_generations", amount: 1 }], "c");
  await assertRejects(
    () => fair.charge("u1", [{ metric: "lecture_minutes", amount: 5 }, { metric: "quiz_generations", amount: 1 }], "d"),
    UsageLimitError,
  );
  assertEquals(events.filter((e) => e.ref === "d").length, 0);
});

Deno.test("the same ref is never charged twice, and release refunds it", async () => {
  const { store, events } = memoryStore();
  const fair = new FairUse(TEST_CONFIG, store, DEC_23);
  await fair.charge("u1", [{ metric: "quiz_generations", amount: 1 }], "lecture-path");
  await fair.charge("u1", [{ metric: "quiz_generations", amount: 1 }], "lecture-path");
  assertEquals(events.length, 1);
  await fair.attachLecture("u1", "lecture-path", 42);
  assertEquals(events[0].lectureId, 42);
  await fair.release("u1", "lecture-path");
  assertEquals(events.length, 0);
});

Deno.test("a null limit is unlimited and check() records nothing", async () => {
  const { store, events } = memoryStore({ u1: "tier_100" });
  const fair = new FairUse(TEST_CONFIG, store, DEC_23);
  for (let i = 0; i < 10; i++) await fair.charge("u1", [{ metric: "quiz_generations", amount: 1 }], `q${i}`);
  await fair.check("u1", "quiz_generations");
  for (let i = 0; i < 5; i++) await fair.charge("u1", [{ metric: "coach_messages", amount: 1 }], `c${i}`);
  await assertRejects(() => fair.check("u1", "coach_messages"), UsageLimitError);
  assertEquals(events.length, 15);
});

Deno.test("the summary shows used, limit and remaining for each metric", async () => {
  const { store } = memoryStore();
  const fair = new FairUse(TEST_CONFIG, store, DEC_23);
  await fair.charge("u1", [{ metric: "lecture_minutes", amount: 30 }, { metric: "quiz_generations", amount: 1 }], "a");
  const summary = await fair.summary("u1");
  assertEquals(summary.plan, "pilot");
  assertEquals(summary.period_start, "2026-12-01");
  assertEquals(summary.resets_on, "2027-01-01");
  assertEquals(summary.metrics, [
    { metric: "lecture_minutes", used: 30, limit: 100, remaining: 70 },
    { metric: "quiz_generations", used: 1, limit: 2, remaining: 1 },
    { metric: "coach_messages", used: 0, limit: 3, remaining: 3 },
  ]);
});

Deno.test("last month's usage doesn't count this month", async () => {
  const { store } = memoryStore();
  await new FairUse(TEST_CONFIG, store, () => new Date("2026-11-20T10:00:00Z"))
    .charge("u1", [{ metric: "coach_messages", amount: 1 }, { metric: "coach_messages", amount: 2 }], "old");
  const december = new FairUse(TEST_CONFIG, store, DEC_23);
  await december.check("u1", "coach_messages", 3);
});

Deno.test("Gemini token counts become one cost row with the caller", () => {
  const body = { usageMetadata: { promptTokenCount: 1200, candidatesTokenCount: 300, thoughtsTokenCount: 50 } };
  assertEquals(llmCallRow("gemini-2.5-flash", body, { feature: "chat", userId: "u1" }), {
    user_id: "u1", lecture_id: null, feature: "chat", model: "gemini-2.5-flash", input_tokens: 1200, output_tokens: 350,
  });
  const row = llmCallRow("m", {}, undefined);
  assertEquals([row.feature, row.input_tokens, row.output_tokens], ["unknown", 0, 0]);
});

Deno.test("features group paths by route, and the context follows async work", async () => {
  assertEquals(featureOf("/lectures/12/flashcards"), "lectures/:id/flashcards");
  assertEquals(featureOf("/chat"), "chat");
  const seen = await llmContext.run({ feature: "lecture_processing", lectureId: 7 }, async () => {
    await new Promise((r) => setTimeout(r, 1));
    return llmContext.getStore();
  });
  assertEquals(seen, { feature: "lecture_processing", lectureId: 7 });
  assertEquals(llmContext.getStore(), undefined);
});
