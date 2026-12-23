import { assertEquals } from "jsr:@std/assert@1";
import {
  type Action,
  buildWeek,
  type CoursePlanInput,
  diffWeeks,
  hasCause,
  isRecent,
  type PlanItemRow,
  quizResults,
} from "./plan_week.ts";

const MINUTES: Record<Action, number> = { assess: 10, practice: 20, review: 5 };

function item(topicId: number, position: number, action: Action): PlanItemRow {
  return { topic_id: topicId, position, action, minutes: MINUTES[action], mastery: action === "assess" ? null : 0.5 };
}

function course(courseId: number, examOn: string | null, items: PlanItemRow[]): CoursePlanInput {
  return { course_id: courseId, exam_on: examOn, items };
}

const TODAY = "2026-12-23"; // a Wednesday

Deno.test("a week has seven days from today, with the exam day marked", () => {
  const days = buildWeek([course(1, "2026-12-27", [item(10, 1, "assess")])], TODAY, 60);
  assertEquals(days.map((d) => d.date), [
    "2026-12-23", "2026-12-24", "2026-12-25", "2026-12-26", "2026-12-27", "2026-12-28", "2026-12-29",
  ]);
  assertEquals(days[4].exams, [1]);
});

Deno.test("work is spread over days inside the daily minutes", () => {
  const items = [1, 2, 3, 4, 5, 6].map((t, i) => item(t, i + 1, "practice"));
  const days = buildWeek([course(1, null, items)], TODAY, 40);
  for (const day of days) assertEquals(day.minutes <= 40, true, day.date);
  assertEquals(days[0].tasks.map((t) => t.topic_id), [1, 2]);
  assertEquals(days[1].tasks.map((t) => t.topic_id), [3, 4]);
});

Deno.test("nothing is planned on or after the exam day", () => {
  const items = [1, 2, 3, 4, 5, 6, 7, 8].map((t, i) => item(t, i + 1, "practice"));
  const days = buildWeek([course(1, "2026-12-26", items)], TODAY, 40);
  for (const day of days.slice(3)) assertEquals(day.tasks.length, 0, day.date);
  // Too much for the time left: it still all fits before the exam, over the daily minutes.
  const placed = days.flatMap((d) => d.tasks).filter((t) => !t.is_follow_up);
  assertEquals(placed.length, 8);
});

Deno.test("the course with the nearer exam goes first", () => {
  const days = buildWeek([
    course(1, null, [item(10, 1, "practice")]),
    course(2, "2026-12-25", [item(20, 1, "practice")]),
  ], TODAY, 20);
  assertEquals(days[0].tasks[0].course_id, 2);
  assertEquals(days[1].tasks[0].course_id, 1);
});

Deno.test("a practice task gets a 5-minute review two days later", () => {
  const days = buildWeek([course(1, null, [item(10, 1, "practice")])], TODAY, 60);
  assertEquals(days[2].tasks, [{
    course_id: 1, topic_id: 10, action: "review", minutes: 5, mastery: 0.5, is_follow_up: true,
  }]);
});

Deno.test("no follow-up when the exam comes first", () => {
  const days = buildWeek([course(1, "2026-12-25", [item(10, 1, "practice")])], TODAY, 60);
  assertEquals(days.flatMap((d) => d.tasks).filter((t) => t.is_follow_up), []);
});

Deno.test("a passed exam leaves the course out of the week", () => {
  const days = buildWeek([course(1, "2026-12-20", [item(10, 1, "practice")])], TODAY, 60);
  assertEquals(days.flatMap((d) => d.tasks), []);
});

Deno.test("2/5 in Deadlocks: 15 more minutes there, and the trees review moves to another day", () => {
  // Before: Deadlocks was a 5-minute review; after a bad quiz it is a 20-minute practice.
  // The new plan puts Deadlocks (topic 2) first, as the weakest topic.
  const before = buildWeek([course(1, null, [item(1, 1, "practice"), item(2, 2, "review"), item(3, 3, "review")])], TODAY, 40);
  const after = buildWeek([course(1, null, [item(2, 1, "practice"), item(1, 2, "practice"), item(3, 3, "review")])], TODAY, 40);
  const changes = diffWeeks(before, after, TODAY);
  const deadlocks = changes.find((c) => c.topic_id === 2 && !c.is_follow_up)!;
  assertEquals(deadlocks.from_action, "review");
  assertEquals(deadlocks.to_action, "practice");
  assertEquals(deadlocks.to_minutes! - deadlocks.from_minutes!, 15);
  const trees = changes.find((c) => c.topic_id === 3)!;
  assertEquals(trees.kind, "changed");
  assertEquals(trees.from_date, "2026-12-23");
  assertEquals(trees.to_date, "2026-12-24");
  // Deadlocks practice now gets its own follow-up review.
  assertEquals(changes.some((c) => c.topic_id === 2 && c.is_follow_up && c.kind === "added"), true);
});

Deno.test("the same plan gives no changes", () => {
  const plan = [course(1, "2026-12-29", [item(1, 1, "practice"), item(2, 2, "assess")])];
  assertEquals(diffWeeks(buildWeek(plan, TODAY, 30), buildWeek(plan, TODAY, 30), TODAY), []);
});

Deno.test("a task only new because the week moved on is not a change", () => {
  const plan = [course(1, null, [1, 2, 3, 4, 5, 6, 7, 8].map((t, i) => item(t, i + 1, "practice")))];
  const yesterday = buildWeek(plan, "2026-12-22", 20);
  const today = buildWeek(plan.map((c) => ({ ...c, items: c.items.slice(1) })), TODAY, 20);
  const added = diffWeeks(yesterday, today, TODAY).filter((c) => c.kind === "added");
  for (const change of added) assertEquals(change.to_date! <= "2026-12-28", true);
});

Deno.test("quiz results per topic, weakest first, only for known topics", () => {
  const courseOfTopic = new Map([[1, 7], [2, 7]]);
  const results = quizResults([
    { topic_id: 1, is_correct: true },
    { topic_id: 2, is_correct: false },
    { topic_id: 2, is_correct: true },
    { topic_id: 2, is_correct: false },
    { topic_id: 9, is_correct: false },
  ], courseOfTopic);
  assertEquals(results, [
    { course_id: 7, topic_id: 2, correct: 1, total: 3 },
    { course_id: 7, topic_id: 1, correct: 1, total: 1 },
  ]);
});

Deno.test("a reason needs something the student did", () => {
  assertEquals(hasCause({ quiz_results: [], exam_changes: [], daily_minutes: null }), false);
  assertEquals(hasCause({ quiz_results: [], exam_changes: [{ course_id: 1, exam_on: "2027-01-05" }], daily_minutes: null }), true);
  assertEquals(hasCause({ quiz_results: [], exam_changes: [], daily_minutes: { from: 60, to: 30 } }), true);
});

Deno.test("a change is shown for three days", () => {
  const now = new Date("2026-12-23T12:00:00Z");
  assertEquals(isRecent("2026-12-21T12:00:00Z", now), true);
  assertEquals(isRecent("2026-12-19T12:00:00Z", now), false);
});
