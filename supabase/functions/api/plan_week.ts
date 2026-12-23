// The study plan as days (audit row 5): spread each course's plan items over the
// next 7 days up to its exam date, inside the student's daily minutes, and say what
// changed since the student last saw the plan, and why. The rules live here, apart
// from the database calls in index.ts, so they can be unit tested with `deno test`.
//
// Days are the student's local days, YYYY-MM-DD (see profile.ts).
//
// Placing tasks:
// - every course's plan items keep their order (weakest topic first, as buildPlan made it);
// - a course's last study day is the day before its exam, or the last day of the week;
// - tasks are placed most urgent course first, each on the earliest day with room in the
//   daily minutes; a task that fits nowhere before the exam goes on the least loaded day;
// - a practice task gets a short follow-up review two days later, when that is still
//   before the exam (spaced practice).
import { addDays, daysBetween } from "./profile.ts";

export const WEEK_LENGTH = 7;
export const FOLLOW_UP_GAP_DAYS = 2;
export const FOLLOW_UP_MINUTES = 5;
export const CHANGE_SHOWN_DAYS = 3;
export const MAX_CHANGE_ITEMS = 20;

export type Action = "assess" | "practice" | "review";

export interface PlanItemRow {
  topic_id: number;
  position: number;
  action: Action;
  minutes: number;
  mastery: number | null;
}

export interface CoursePlanInput {
  course_id: number;
  exam_on: string | null;
  items: PlanItemRow[];
}

export interface WeekTask {
  course_id: number;
  topic_id: number;
  action: Action;
  minutes: number;
  mastery: number | null;
  /** A short review placed after a practice task, not a plan item of its own. */
  is_follow_up: boolean;
}

export interface WeekDay {
  date: string;
  minutes: number;
  tasks: WeekTask[];
  /** Courses whose exam is on this day. */
  exams: number[];
}

export interface ChangeItem {
  kind: "added" | "removed" | "changed";
  course_id: number;
  topic_id: number;
  is_follow_up: boolean;
  from_date: string | null;
  to_date: string | null;
  from_action: Action | null;
  to_action: Action | null;
  from_minutes: number | null;
  to_minutes: number | null;
}

export interface QuizResult {
  course_id: number;
  topic_id: number;
  correct: number;
  total: number;
}

export interface ExamChange {
  course_id: number;
  exam_on: string | null;
}

/** Why the plan changed. Empty lists mean nothing the student did explains it. */
export interface ChangeReason {
  quiz_results: QuizResult[];
  exam_changes: ExamChange[];
  daily_minutes: { from: number; to: number } | null;
}

/** The last day a course can be studied this week, as an index from today; -1 if its exam has passed. */
function lastDay(examOn: string | null, today: string, length: number): number {
  if (!examOn) return length - 1;
  const untilExam = daysBetween(today, examOn);
  if (untilExam < 0) return -1;
  return Math.min(length - 1, Math.max(0, untilExam - 1));
}

interface Pending {
  course: CoursePlanInput;
  item: PlanItemRow;
  deadline: number;
}

function place(load: number[], minutes: number, from: number, deadline: number, budget: number): number {
  for (let day = from; day <= deadline; day++) {
    if (load[day] + minutes <= budget) return day;
  }
  // Nothing has room before the exam: the least loaded day still before it.
  let best = from;
  for (let day = from; day <= deadline; day++) if (load[day] < load[best]) best = day;
  return best;
}

/** Spreads the courses' plans over [length] days from [today]. */
export function buildWeek(
  courses: CoursePlanInput[],
  today: string,
  dailyMinutes: number,
  length: number = WEEK_LENGTH,
): WeekDay[] {
  const days: WeekDay[] = Array.from({ length }, (_, i) => ({ date: addDays(today, i), minutes: 0, tasks: [], exams: [] }));
  for (const course of courses) {
    if (!course.exam_on) continue;
    const index = daysBetween(today, course.exam_on);
    if (index >= 0 && index < length) days[index].exams.push(course.course_id);
  }
  const pending: Pending[] = courses.flatMap((course) =>
    [...course.items].sort((a, b) => a.position - b.position || a.topic_id - b.topic_id)
      .map((item) => ({ course, item, deadline: lastDay(course.exam_on, today, length) }))
  ).filter((p) => p.deadline >= 0);
  // Most urgent course first; inside a course, plan order; ties by course id.
  pending.sort((a, b) =>
    a.deadline - b.deadline || a.item.position - b.item.position || a.course.course_id - b.course.course_id
  );
  const load = days.map(() => 0);
  const add = (day: number, task: WeekTask) => {
    days[day].tasks.push(task);
    load[day] += task.minutes;
    days[day].minutes = load[day];
  };
  const followUps: { from: number; deadline: number; task: WeekTask }[] = [];
  for (const { course, item, deadline } of pending) {
    const task: WeekTask = {
      course_id: course.course_id,
      topic_id: item.topic_id,
      action: item.action,
      minutes: item.minutes,
      mastery: item.mastery,
      is_follow_up: false,
    };
    const day = place(load, item.minutes, 0, deadline, dailyMinutes);
    add(day, task);
    if (item.action === "practice" && day + FOLLOW_UP_GAP_DAYS <= deadline) {
      followUps.push({
        from: day + FOLLOW_UP_GAP_DAYS,
        deadline,
        task: { ...task, action: "review", minutes: FOLLOW_UP_MINUTES, is_follow_up: true },
      });
    }
  }
  for (const { from, deadline, task } of followUps) add(place(load, task.minutes, from, deadline, dailyMinutes), task);
  return days;
}

function taskKey(task: { course_id: number; topic_id: number; is_follow_up: boolean }): string {
  return `${task.course_id}:${task.topic_id}:${task.is_follow_up ? "f" : "m"}`;
}

function indexTasks(days: WeekDay[], from: string): Map<string, { date: string; task: WeekTask }> {
  const out = new Map<string, { date: string; task: WeekTask }>();
  for (const day of days) {
    if (day.date < from) continue;
    for (const task of day.tasks) if (!out.has(taskKey(task))) out.set(taskKey(task), { date: day.date, task });
  }
  return out;
}

/** What moved, was added, dropped or changed size between two weeks, from [today] on. */
export function diffWeeks(before: WeekDay[], after: WeekDay[], today: string): ChangeItem[] {
  // A task on a day the old week did not reach yet is new only because the week moved on.
  const oldLast = before.length ? before[before.length - 1].date : today;
  const old = indexTasks(before, today);
  const now = indexTasks(after, today);
  const items: ChangeItem[] = [];
  const base = (task: WeekTask) => ({ course_id: task.course_id, topic_id: task.topic_id, is_follow_up: task.is_follow_up });
  for (const [key, { date, task }] of now) {
    const was = old.get(key);
    if (!was) {
      if (date > oldLast) continue;
      items.push({
        kind: "added", ...base(task), from_date: null, to_date: date, from_action: null, to_action: task.action,
        from_minutes: null, to_minutes: task.minutes,
      });
    } else if (was.date !== date || was.task.minutes !== task.minutes || was.task.action !== task.action) {
      items.push({
        kind: "changed", ...base(task), from_date: was.date, to_date: date, from_action: was.task.action,
        to_action: task.action, from_minutes: was.task.minutes, to_minutes: task.minutes,
      });
    }
  }
  for (const [key, { date, task }] of old) {
    if (now.has(key)) continue;
    items.push({
      kind: "removed", ...base(task), from_date: date, to_date: null, from_action: task.action, to_action: null,
      from_minutes: task.minutes, to_minutes: null,
    });
  }
  return items.slice(0, MAX_CHANGE_ITEMS);
}

/** Quiz answers since the last plan, per topic. */
export function quizResults(
  attempts: { topic_id: number; is_correct: boolean }[],
  courseOfTopic: Map<number, number>,
): QuizResult[] {
  const byTopic = new Map<number, QuizResult>();
  for (const attempt of attempts) {
    const courseId = courseOfTopic.get(attempt.topic_id);
    if (courseId === undefined) continue;
    const row = byTopic.get(attempt.topic_id) ?? { course_id: courseId, topic_id: attempt.topic_id, correct: 0, total: 0 };
    row.total += 1;
    if (attempt.is_correct) row.correct += 1;
    byTopic.set(attempt.topic_id, row);
  }
  // Weakest result first, so the app can name it.
  return [...byTopic.values()].sort((a, b) => a.correct / a.total - b.correct / b.total || b.total - a.total);
}

/** Whether a reason names something the student did. */
export function hasCause(reason: ChangeReason): boolean {
  return reason.quiz_results.length > 0 || reason.exam_changes.length > 0 || reason.daily_minutes !== null;
}

/** Whether the latest change is recent enough to show on the plan. */
export function isRecent(createdAt: string, now: Date): boolean {
  return now.getTime() - new Date(createdAt).getTime() <= CHANGE_SHOWN_DAYS * 86_400_000;
}
