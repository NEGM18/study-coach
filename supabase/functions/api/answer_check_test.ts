// Run: deno test supabase/functions/api/answer_check_test.ts
// The model is faked: each test decides what every "sample" answers.
import { assertEquals } from "jsr:@std/assert@1";
import {
  type AnswerSampler,
  checkAnswerKeys,
  choiceOrder,
  judge,
  type QuizDraft,
  readAnswerCheckConfig,
  type SampleQuestion,
} from "./answer_check.ts";

const config = { samples: 3, minAgreement: 0.6, temperature: 0.7 };

function draft(stem: string, answer: number): QuizDraft {
  return { stem, choices: ["alpha", "beta", "gamma", "delta"], answer_index: answer, topic_id: 1 };
}

/** A fake model that answers with the choice text it is told, wherever the shuffle put it. */
function fakeModel(answers: Record<string, string[]>): AnswerSampler {
  return (questions: SampleQuestion[], sample: number) =>
    Promise.resolve(questions.map((q) => {
      const text = answers[q.stem]?.[sample];
      return text === undefined ? null : q.choices.indexOf(text);
    }));
}

Deno.test("keeps a question every sample agrees with, at agreement 1", async () => {
  const result = await checkAnswerKeys([draft("q1", 1)], fakeModel({ q1: ["beta", "beta", "beta"] }), config);
  assertEquals(result.kept.map((q) => [q.stem, q.answer_agreement]), [["q1", 1]]);
  assertEquals(result.dropped, 0);
});

Deno.test("keeps a 2 of 3 majority for the key and records 0.667", async () => {
  const result = await checkAnswerKeys([draft("q1", 0)], fakeModel({ q1: ["alpha", "gamma", "alpha"] }), config);
  assertEquals(result.kept[0].answer_agreement, 0.667);
});

Deno.test("drops a question whose samples settle on another choice", async () => {
  const drafts = [draft("good", 2), draft("wrong key", 0)];
  const model = fakeModel({ good: ["gamma", "gamma", "gamma"], "wrong key": ["beta", "beta", "alpha"] });
  const result = await checkAnswerKeys(drafts, model, config);
  assertEquals(result.kept.map((q) => q.stem), ["good"]);
  assertEquals(result.dropped, 1);
});

Deno.test("drops a question when the samples all disagree", async () => {
  const result = await checkAnswerKeys([draft("q1", 0)], fakeModel({ q1: ["alpha", "beta", "gamma"] }), config);
  assertEquals(result.kept.length, 0);
});

Deno.test("a sample that skips a question counts against the key", async () => {
  const strict = { ...config, minAgreement: 1 };
  const result = await checkAnswerKeys([draft("q1", 0)], fakeModel({ q1: ["alpha", "alpha"] }), strict);
  assertEquals(result.kept.length, 0);
});

Deno.test("a failed sample is left out; the rest still decide", async () => {
  const flaky: AnswerSampler = (questions, sample) =>
    sample === 1 ? Promise.reject(new Error("timeout")) : fakeModel({ q1: ["delta", "x", "delta"] })(questions, sample);
  const result = await checkAnswerKeys([draft("q1", 3)], flaky, config);
  assertEquals(result.samplesAnswered, 2);
  assertEquals(result.kept[0].answer_agreement, 1);
});

Deno.test("when every sample fails, drafts are kept unchecked", async () => {
  const down: AnswerSampler = () => Promise.reject(new Error("Gemini failed"));
  const result = await checkAnswerKeys([draft("q1", 0)], down, config);
  assertEquals(result.samplesAnswered, 0);
  assertEquals(result.kept.map((q) => q.answer_agreement), [null]);
});

Deno.test("samples 0 turns the check off", async () => {
  let calls = 0;
  const counting: AnswerSampler = (q) => {
    calls++;
    return Promise.resolve(q.map(() => 0));
  };
  const result = await checkAnswerKeys([draft("q1", 2)], counting, { ...config, samples: 0 });
  assertEquals(calls, 0);
  assertEquals(result.kept[0].answer_agreement, null);
});

Deno.test("each sample runs once and sees the key hidden", async () => {
  const seen: SampleQuestion[][] = [];
  const spy: AnswerSampler = (questions) => {
    seen.push(questions);
    return Promise.resolve(questions.map(() => 0));
  };
  await checkAnswerKeys([draft("q1", 1)], spy, { ...config, samples: 5 });
  assertEquals(seen.length, 5);
  assertEquals(Object.keys(seen[0][0]).sort(), ["choices", "stem"]);
});

Deno.test("choiceOrder is a fixed permutation; the first sample keeps the drafted order", () => {
  assertEquals(choiceOrder(4, 0, 0), [0, 1, 2, 3]);
  for (let s = 1; s < 5; s++) {
    assertEquals([...choiceOrder(4, s, 2)].sort(), [0, 1, 2, 3]);
    assertEquals(choiceOrder(4, s, 2), choiceOrder(4, s, 2));
  }
});

Deno.test("judge needs the key to beat every rival choice", () => {
  assertEquals(judge(draft("q", 0), [0, 1], 0.5), null); // a tie is not agreement
  assertEquals(judge(draft("q", 0), [0, 0, 1, 1, 0], 0.6)?.answer_agreement, 0.6);
});

Deno.test("config reads env, clamps it and falls back to the defaults", () => {
  const env = (values: Record<string, string>) => (name: string) => values[name];
  assertEquals(readAnswerCheckConfig(env({})), { samples: 3, minAgreement: 0.6, temperature: 0.7 });
  assertEquals(
    readAnswerCheckConfig(env({ ANSWER_CHECK_SAMPLES: "5", ANSWER_CHECK_MIN_AGREEMENT: "0.2", ANSWER_CHECK_TEMPERATURE: "x" })),
    { samples: 5, minAgreement: 0.5, temperature: 0.7 },
  );
});
