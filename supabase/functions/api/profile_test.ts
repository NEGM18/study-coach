// deno test supabase/functions/api/profile_test.ts
import { assertEquals, assertThrows } from "jsr:@std/assert@1";
import {
  addDays,
  cleanProfilePatch,
  cleanStudySession,
  daysBetween,
  InvalidInput,
  isTimeZone,
  localDay,
  parseExamDate,
  streakFrom,
  studySessionKey,
  weeklyMinutes,
} from "./profile.ts";

Deno.test("localDay uses Cairo time, not UTC", () => {
  // 23:30 UTC on Dec 22 is already Dec 23 in Cairo (UTC+2).
  assertEquals(localDay(new Date("2026-12-22T23:30:00Z"), "Africa/Cairo"), "2026-12-23");
  assertEquals(localDay(new Date("2026-12-22T21:30:00Z"), "Africa/Cairo"), "2026-12-22");
  assertEquals(localDay(new Date("2026-12-22T23:30:00Z"), "UTC"), "2026-12-22");
});

Deno.test("isTimeZone rejects a made-up zone", () => {
  assertEquals(isTimeZone("Africa/Cairo"), true);
  assertEquals(isTimeZone("Mars/Olympus"), false);
});

Deno.test("addDays and daysBetween cross months and years", () => {
  assertEquals(addDays("2026-12-31", 1), "2027-01-01");
  assertEquals(addDays("2027-03-01", -1), "2027-02-28");
  assertEquals(daysBetween("2026-12-23", "2027-01-05"), 13);
  assertEquals(daysBetween("2026-12-23", "2026-12-20"), -3);
});

Deno.test("streak counts consecutive days ending today", () => {
  const days = ["2026-12-23", "2026-12-22", "2026-12-21", "2026-12-19"];
  assertEquals(streakFrom(days, "2026-12-23"), { streak_days: 3, studied_today: true });
});

Deno.test("streak stays alive until today ends", () => {
  const days = ["2026-12-22", "2026-12-21"];
  assertEquals(streakFrom(days, "2026-12-23"), { streak_days: 2, studied_today: false });
});

Deno.test("streak is zero after a missed day", () => {
  assertEquals(streakFrom(["2026-12-21", "2026-12-20"], "2026-12-23"), { streak_days: 0, studied_today: false });
  assertEquals(streakFrom([], "2026-12-23"), { streak_days: 0, studied_today: false });
});

Deno.test("streak counts a day once however many sessions it has", () => {
  const days = ["2026-12-23", "2026-12-23", "2026-12-22"];
  assertEquals(streakFrom(days, "2026-12-23").streak_days, 2);
});

Deno.test("weekly minutes are 7 days, oldest first, today last", () => {
  const rows = [
    { studied_on: "2026-12-23", minutes: 20 },
    { studied_on: "2026-12-23", minutes: 10 },
    { studied_on: "2026-12-17", minutes: 45 },
    { studied_on: "2026-12-16", minutes: 99 }, // 8 days ago: outside the week
  ];
  assertEquals(weeklyMinutes(rows, "2026-12-23"), [45, 0, 0, 0, 0, 0, 30]);
});

Deno.test("exam date must be a real day in range", () => {
  const today = "2026-12-23";
  assertEquals(parseExamDate("2027-01-15", today), "2027-01-15");
  assertEquals(parseExamDate("2026-12-22", today), "2026-12-22"); // time zone slack
  for (const bad of ["2026-12-01", "2027-02-30", "15/01/2027", "2029-01-01", 20270115, null]) {
    assertThrows(() => parseExamDate(bad, today), InvalidInput);
  }
});

Deno.test("profile patch trims the name and checks every field", () => {
  assertEquals(cleanProfilePatch({ display_name: "  عمر   نجم ", daily_minutes: 45 }), {
    display_name: "عمر نجم",
    daily_minutes: 45,
  });
  assertEquals(cleanProfilePatch({ locale: "en" }), { locale: "en" });
  assertThrows(() => cleanProfilePatch({}), InvalidInput);
  assertThrows(() => cleanProfilePatch({ locale: "fr" }), InvalidInput);
  assertThrows(() => cleanProfilePatch({ daily_minutes: 5 }), InvalidInput);
  assertThrows(() => cleanProfilePatch({ daily_minutes: 30.5 }), InvalidInput);
  assertThrows(() => cleanProfilePatch({ display_name: "x".repeat(81) }), InvalidInput);
  assertThrows(() => cleanProfilePatch({ streak_days: 99 }), InvalidInput);
  assertEquals(cleanProfilePatch({ university: "  جامعة   المنصورة الجديدة ", faculty: "" }), {
    university: "جامعة المنصورة الجديدة",
    faculty: "",
  });
  assertThrows(() => cleanProfilePatch({ university: "x".repeat(121) }), InvalidInput);
  assertThrows(() => cleanProfilePatch({ faculty: 3 }), InvalidInput);
});

Deno.test("study session needs a known source and a key", () => {
  assertEquals(cleanStudySession({ source: "plan_task", source_key: "2-14-practice", course_id: 2, minutes: 20 }), {
    source: "plan_task",
    source_key: "2-14-practice",
    course_id: 2,
    minutes: 20,
  });
  assertEquals(cleanStudySession({ source: "lecture", source_key: "lecture-7" }), {
    source: "lecture",
    source_key: "lecture-7",
    course_id: null,
    minutes: 0,
  });
  assertThrows(() => cleanStudySession({ source: "gym", source_key: "a" }), InvalidInput);
  assertThrows(() => cleanStudySession({ source: "quiz", source_key: " " }), InvalidInput);
  assertThrows(() => cleanStudySession({ source: "quiz", source_key: "a", minutes: 601 }), InvalidInput);
  // The app can't pick the day: the server decides which day a session counts for.
  assertThrows(() => cleanStudySession({ source: "quiz", source_key: "a", studied_on: "2026-12-01" }), InvalidInput);
});

Deno.test("study session key comes from the query string", () => {
  const params = new URLSearchParams({ source: "plan_task", source_key: "2-14-practice" });
  assertEquals(studySessionKey(params), { source: "plan_task", source_key: "2-14-practice" });
  assertThrows(() => studySessionKey(new URLSearchParams({ source: "plan_task" })), InvalidInput);
});
