import { assertEquals, assertThrows } from "jsr:@std/assert@1";
import {
  type Candidate,
  InvalidQuizRequest,
  parseQuizRequest,
  type QuizRequest,
  seededRandom,
  selectQuestions,
  type SelectionContext,
} from "./quiz_selection.ts";

function q(questionId: number, topicId: number, lectureId = 1): Candidate {
  return { question_id: questionId, topic_id: topicId, lecture_id: lectureId, stem: `Q${questionId}`, choices: ["a", "b"], answer_agreement: null };
}

function context(over: Partial<SelectionContext> = {}): SelectionContext {
  return { lastResult: new Map(), mastery: new Map(), topicOrder: [1, 2, 3, 4, 5, 6], random: seededRandom(42), ...over };
}

function request(over: Partial<QuizRequest>): QuizRequest {
  return { scope: "course", courseId: 1, lectureId: null, topicIds: [], count: 5, ...over };
}

// Topics 1..3 with 6 questions each: ids 10x for topic 1, 20x for topic 2, 30x for topic 3.
const COURSE: Candidate[] = [1, 2, 3].flatMap((t) => [1, 2, 3, 4, 5, 6].map((n) => q(t * 100 + n, t)));

Deno.test("parse: a topic quiz with 10 questions", () => {
  const params = new URLSearchParams("scope=topic&course_id=3&topic_id=7,9,7&count=10");
  assertEquals(parseQuizRequest(params), { scope: "topic", courseId: 3, lectureId: null, topicIds: [7, 9], count: 10 });
});

Deno.test("parse: defaults to 5 questions, placement too", () => {
  assertEquals(parseQuizRequest(new URLSearchParams("scope=course&course_id=1")).count, 5);
  assertEquals(parseQuizRequest(new URLSearchParams("scope=placement&course_id=1")).count, 5);
  assertEquals(parseQuizRequest(new URLSearchParams("scope=lecture&lecture_id=4")).lectureId, 4);
});

Deno.test("parse: bad requests are refused", () => {
  for (
    const query of [
      "scope=everything&course_id=1",
      "scope=topic&course_id=1",
      "scope=lecture&course_id=1",
      "scope=course",
      "scope=course&course_id=1&count=0",
      "scope=course&course_id=1&count=31",
      "scope=course&course_id=1&count=2.5",
      "scope=topic&course_id=1&topic_id=1,x",
      "scope=course&course_id=-1",
    ]
  ) {
    assertThrows(() => parseQuizRequest(new URLSearchParams(query)), InvalidQuizRequest, undefined, query);
  }
});

Deno.test("a topic quiz only asks about that topic and keeps the count", () => {
  const picked = selectQuestions(COURSE, request({ scope: "topic", topicIds: [2], count: 5 }), context());
  assertEquals(picked.length, 5);
  assertEquals(picked.every((p) => p.topic_id === 2), true);
  assertEquals(new Set(picked.map((p) => p.question_id)).size, 5);
});

Deno.test("10 and 15 question quizzes get 10 and 15 different questions", () => {
  for (const count of [10, 15]) {
    const picked = selectQuestions(COURSE, request({ count }), context());
    assertEquals(new Set(picked.map((p) => p.question_id)).size, count);
  }
});

Deno.test("asking for more questions than exist returns all there are", () => {
  const picked = selectQuestions(COURSE, request({ scope: "topic", topicIds: [1], count: 15 }), context());
  assertEquals(picked.length, 6);
});

Deno.test("a course quiz spreads over every topic, weakest topic first", () => {
  const mastery = new Map([[1, 0.9], [2, 0.2], [3, 0.5]]);
  const picked = selectQuestions(COURSE, request({ count: 6 }), context({ mastery }));
  assertEquals(picked.map((p) => p.topic_id), [2, 3, 1, 2, 3, 1]);
});

Deno.test("questions never answered come before wrong ones, and right ones come last", () => {
  const lecture = [q(1, 1), q(2, 1), q(3, 1), q(4, 1)];
  const lastResult = new Map([[1, true], [2, false], [3, true]]);
  const picked = selectQuestions(lecture, request({ scope: "lecture", lectureId: 1, count: 3 }), context({ lastResult }));
  assertEquals(picked.map((p) => p.question_id).slice(0, 2), [4, 2]);
  assertEquals([1, 3].includes(picked[2].question_id), true);
});

Deno.test("two quizzes with different randomness get a different order", () => {
  const a = selectQuestions(COURSE, request({ scope: "topic", topicIds: [1], count: 6 }), context({ random: seededRandom(1) }));
  const b = selectQuestions(COURSE, request({ scope: "topic", topicIds: [1], count: 6 }), context({ random: seededRandom(2) }));
  assertEquals(a.map((p) => p.question_id).join() === b.map((p) => p.question_id).join(), false);
});

Deno.test("placement asks one question per unassessed topic, spread over the syllabus", () => {
  const course = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10].flatMap((t) => [q(t * 100 + 1, t), q(t * 100 + 2, t)]);
  const topicOrder = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10];
  const mastery = new Map([[3, 0.4]]);
  const picked = selectQuestions(course, request({ scope: "placement", count: 5 }), context({ mastery, topicOrder }));
  const topics = picked.map((p) => p.topic_id);
  assertEquals(topics.length, 5);
  assertEquals(new Set(topics).size, 5);
  assertEquals(topics.includes(3), false);
  assertEquals(topics[0], 1);
  assertEquals(topics.includes(10) || topics.includes(9), true);
});

Deno.test("placement with fewer topics than questions still asks 5", () => {
  const picked = selectQuestions(COURSE, request({ scope: "placement", count: 5 }), context());
  assertEquals(picked.length, 5);
  assertEquals(new Set(picked.map((p) => p.topic_id)), new Set([1, 2, 3]));
});

Deno.test("an empty pool gives an empty quiz", () => {
  assertEquals(selectQuestions([], request({ scope: "placement" }), context()), []);
  assertEquals(selectQuestions(COURSE, request({ scope: "topic", topicIds: [99] }), context()), []);
});
