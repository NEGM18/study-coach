// deno test supabase/functions/api/preferences_test.ts
// Runs the "which explanation is clearer?" logic with an in-memory store and a
// fake LLM: no Supabase, no Gemini key, no network.
import { assert, assertEquals, assertRejects, assertStringIncludes } from "jsr:@std/assert@1";
import {
  ASK_RATE, coachStyleLine, type Explanation, explainAnswer, explanationPrompt, fitBradleyTerry, hashUnit, type Json,
  type Llm, parseExplanations, parseLang, type Pick, planExplanations, PreferenceError, type PreferenceStore,
  preferenceSummary, rankStyles, recordPreference, relevantChunks, type Style, studentScores, WARMUP_PICKS, zeroScores,
} from "./preferences.ts";

const QUESTION = {
  question_id: 7, course_id: 1, lecture_id: 8, topic_id: 3,
  stem: "Which traversal uses a queue to visit nodes level by level?",
  choices: ["Breadth-first search (BFS)", "Depth-first search (DFS)", "Inorder", "Preorder"], answer_index: 0,
};
const CHUNKS = [
  { chunk_id: "8:1", text: "A stack gives depth-first order.", slide_no: 5, topic_id: 2 },
  { chunk_id: "8:2", text: "BFS keeps a queue of neighbors and visits nodes level by level.", slide_no: 6, topic_id: 3 },
];

function pick(chosen: Style, rejected: Style, questionId = 1): Pick {
  return { question_id: questionId, chosen_style: chosen, rejected_style: rejected };
}

/** In-memory store with the same behaviour as the Supabase one in index.ts. */
function fakeStore(opts: { answered?: boolean; member?: boolean; picks?: Pick[]; classPicks?: Pick[] } = {}) {
  const explanations: Explanation[] = [];
  const saved: Json[] = [];
  const picks = [...(opts.picks ?? [])];
  let nextId = 100;
  const store: PreferenceStore = {
    question: (id) => Promise.resolve(id === 999 ? null : { ...QUESTION, question_id: id }),
    requireMember: () => opts.member === false ? Promise.reject(new PreferenceError(403, "Not a member")) : Promise.resolve(),
    hasAnswered: () => Promise.resolve(opts.answered ?? true),
    explanations: (qid, lang) => Promise.resolve(explanations.filter((e) => e.question_id === qid && e.lang === lang)),
    saveExplanations: (rows) => {
      for (const r of rows) {
        if (!explanations.some((e) => e.question_id === r.question_id && e.style === r.style && e.lang === r.lang)) {
          explanations.push({ ...r, explanation_id: nextId++ });
        }
      }
      return store.explanations(rows[0].question_id, rows[0].lang);
    },
    chunks: () => Promise.resolve(CHUNKS),
    lectureTitle: () => Promise.resolve("Lecture 8: Graphs"),
    picks: () => Promise.resolve(picks),
    classPicks: () => Promise.resolve(opts.classPicks ?? []),
    savePick: (_uid, row) => {
      saved.push(row);
      picks.unshift({ question_id: row.question_id, chosen_style: row.chosen.style, rejected_style: row.rejected.style });
      return Promise.resolve();
    },
  };
  return { store, explanations, saved, picks };
}

/** A fake LLM that writes one explanation per asked style and records each prompt. */
function fakeLlm(calls: string[]): Llm {
  return (prompt, _schema, temperature) => {
    calls.push(prompt);
    assertEquals(temperature, 0.2);
    const styles = [...prompt.matchAll(/^- (step_by_step|analogy|example|definition):/gm)].map((m) => m[1]);
    // Cite the excerpt about BFS by the number the prompt gave it.
    const i = Number(/^\[(\d+)\][^\n]*BFS keeps a queue/m.exec(prompt)?.[1]);
    return Promise.resolve({ i, explanations: styles.map((style) => ({ style, text: `**${style}** text` })) });
  };
}

// ------------------------------------------------------------------ reward model

Deno.test("Bradley-Terry ranks the style a student keeps choosing first", () => {
  const scores = fitBradleyTerry([pick("analogy", "step_by_step"), pick("analogy", "definition"), pick("analogy", "example")]);
  assertEquals(rankStyles(scores)[0], "analogy");
  assert(scores.analogy > 0 && scores.step_by_step < 0);
});

Deno.test("Bradley-Terry with no picks stays at the prior", () => {
  assertEquals(fitBradleyTerry([]), zeroScores());
  assertEquals(rankStyles(zeroScores()), ["step_by_step", "analogy", "example", "definition"]);
});

Deno.test("Bradley-Terry probabilities follow the win rate", () => {
  // 3 wins and 1 loss of example over definition, weak prior: P(example beats definition) near 0.75.
  const picks = [pick("example", "definition"), pick("example", "definition"), pick("example", "definition"), pick("definition", "example")];
  const s = fitBradleyTerry(picks, zeroScores(), 0.01, 3000);
  const p = 1 / (1 + Math.exp(-(s.example - s.definition)));
  assert(Math.abs(p - 0.75) < 0.03, `p=${p}`);
});

Deno.test("the class prior orders styles for a new student, but own picks win", () => {
  const classPicks = Array.from({ length: 10 }, () => pick("example", "analogy"));
  assertEquals(rankStyles(studentScores([], classPicks))[0], "example");
  const own = [pick("analogy", "example"), pick("analogy", "example"), pick("analogy", "step_by_step")];
  assertEquals(rankStyles(studentScores(own, classPicks))[0], "analogy");
});

// ------------------------------------------------------------------ which explanations to show

Deno.test("a new student is always asked, with the best style against an untried one", () => {
  const plan = planExplanations("u1", 7, [], zeroScores());
  assert(plan.ask);
  assertEquals(plan.styles.length, 2);
  assert(plan.styles.includes("step_by_step"));
});

Deno.test("after the warm-up about a third of answers ask, the rest use the best style", () => {
  const own = Array.from({ length: WARMUP_PICKS }, (_, i) => pick("example", "analogy", 1000 + i));
  const scores = studentScores(own, []);
  let asked = 0;
  for (let q = 1; q <= 600; q++) {
    const plan = planExplanations("u1", q, own, scores);
    if (plan.ask) asked++;
    else assertEquals(plan.styles, ["example"]);
  }
  assert(Math.abs(asked / 600 - ASK_RATE) < 0.08, `asked ${asked}`);
});

Deno.test("a question already picked shows the chosen style and does not ask again", () => {
  const plan = planExplanations("u1", 7, [pick("definition", "analogy", 7)], zeroScores());
  assertEquals(plan, { ask: false, styles: ["definition"] });
});

Deno.test("the favourite is not always explanation A", () => {
  const firsts = new Set<string>();
  for (let q = 1; q <= 40; q++) firsts.add(planExplanations("u1", q, [], zeroScores()).styles[0]);
  assertEquals(firsts.size, 2);
  assert(hashUnit("a") !== hashUnit("b"));
});

// ------------------------------------------------------------------ prompt and parsing

Deno.test("the prompt names the right answer, the styles, the language and the excerpts", () => {
  const prompt = explanationPrompt(QUESTION, CHUNKS, ["step_by_step", "analogy"], "ar");
  assertStringIncludes(prompt, 'Right answer: Breadth-first search (BFS)');
  assertStringIncludes(prompt, "- step_by_step:");
  assertStringIncludes(prompt, "- analogy:");
  assertStringIncludes(prompt, "Egyptian Arabic");
  assertStringIncludes(prompt, "[1] (slide 6) BFS keeps a queue");
  assertStringIncludes(explanationPrompt(QUESTION, relevantChunks(QUESTION, CHUNKS), ["analogy"], "en"), "[0] (slide 6)");
});

Deno.test("relevant excerpts put the question's topic first", () => {
  assertEquals(relevantChunks(QUESTION, CHUNKS)[0].chunk_id, "8:2");
});

Deno.test("parsing drops unknown styles, duplicates, empty text and markdown", () => {
  const rows = parseExplanations({
    i: 1,
    explanations: [
      { style: "analogy", text: "  Like a **line** at the bank. " },
      { style: "analogy", text: "duplicate" },
      { style: "poem", text: "not asked" },
      { style: "step_by_step", text: "" },
    ],
  }, ["analogy", "step_by_step"], CHUNKS);
  assertEquals(rows, [{ style: "analogy", text: "Like a line at the bank.", chunk_id: "8:2" }]);
  assertEquals(parseExplanations({ i: 99, explanations: [{ style: "analogy", text: "x" }] }, ["analogy"], CHUNKS)[0].chunk_id, null);
});

Deno.test("language comes from the app, else from the question's script", () => {
  assertEquals(parseLang("en", "سؤال"), "en");
  assertEquals(parseLang(undefined, "أي خوارزمية تستخدم queue؟"), "ar");
  assertEquals(parseLang("fr", "Which?"), "en");
});

// ------------------------------------------------------------------ handlers

Deno.test("explainAnswer sends a labelled pair from the lecture, and caches it for the class", async () => {
  const { store, explanations } = fakeStore();
  const calls: string[] = [];
  const out = await explainAnswer(store, fakeLlm(calls), "u1", 7, { lang: "en" });
  assertEquals(out.ask_preference, true);
  const list = out.explanations as Json[];
  assertEquals(list.map((e) => e.label), ["A", "B"]);
  assertEquals(list[0].text, `${list[0].style} text`);
  assertEquals(out.source, { lecture_id: 8, lecture_title: "Lecture 8: Graphs", slide_no: 6 });
  assertEquals(explanations.length, 2);
  // A classmate with the same plan gets the stored explanations: no second LLM call.
  await explainAnswer(store, fakeLlm(calls), "u1", 7, { lang: "en" });
  assertEquals(calls.length, 1);
});

Deno.test("explainAnswer refuses before the student answered, and for other courses", async () => {
  const llm = fakeLlm([]);
  await assertRejects(() => explainAnswer(fakeStore({ answered: false }).store, llm, "u1", 7, {}), PreferenceError, "Answer the question first");
  await assertRejects(() => explainAnswer(fakeStore({ member: false }).store, llm, "u1", 7, {}), PreferenceError, "Not a member");
  await assertRejects(() => explainAnswer(fakeStore().store, llm, "u1", 999, {}), PreferenceError, "Question not found");
});

Deno.test("explainAnswer shows one explanation in the preferred style when it does not ask", async () => {
  const own = Array.from({ length: 8 }, (_, i) => pick("example", "definition", 1000 + i));
  const { store } = fakeStore({ picks: own });
  const scores = studentScores(own, []);
  let qid = 1;
  while (planExplanations("u1", qid, own, scores).ask) qid++;
  const out = await explainAnswer(store, fakeLlm([]), "u1", qid, { lang: "en" });
  assertEquals(out.ask_preference, false);
  assertEquals((out.explanations as Json[]).map((e) => [e.style, e.label]), [["example", null]]);
});

Deno.test("explainAnswer says unavailable instead of failing when the LLM is down", async () => {
  const down: Llm = () => Promise.reject(new Error("Gemini failed"));
  const out = await explainAnswer(fakeStore().store, down, "u1", 7, {});
  assertEquals(out.status, "unavailable");
  assertEquals(out.explanations, []);
});

Deno.test("recordPreference stores (question, better, worse) and moves the ranking", async () => {
  const { store, saved } = fakeStore();
  const shown = await explainAnswer(store, fakeLlm([]), "u1", 7, { lang: "en" });
  const [a, b] = shown.explanations as Json[];
  const out = await recordPreference(store, "u1", {
    question_id: 7, chosen_explanation_id: b.explanation_id, rejected_explanation_id: a.explanation_id,
  });
  assertEquals(saved.length, 1);
  assertEquals((saved[0].chosen as Explanation).explanation_id, b.explanation_id);
  assertEquals(out.chosen_style, b.style);
  assertEquals(out.pick_count, 1);
  assertEquals(out.preferred_style, b.style);
});

Deno.test("recordPreference rejects bad bodies", async () => {
  const { store } = fakeStore();
  const shown = await explainAnswer(store, fakeLlm([]), "u1", 7, { lang: "en" });
  const [a] = shown.explanations as Json[];
  const bad = [
    { question_id: 7, chosen_explanation_id: a.explanation_id, rejected_explanation_id: a.explanation_id },
    { question_id: 7, chosen_explanation_id: a.explanation_id, rejected_explanation_id: 55555 },
    { question_id: 7, chosen_explanation_id: 1, rejected_explanation_id: 2, extra: true },
    { question_id: "x", chosen_explanation_id: 1, rejected_explanation_id: 2 },
  ];
  for (const body of bad) {
    const error = await assertRejects(() => recordPreference(store, "u1", body as Json), PreferenceError);
    assertEquals(error.status, 422);
  }
});

Deno.test("the coach is told the student's style only once it is clear", async () => {
  assertEquals(coachStyleLine([pick("analogy", "example")], studentScores([pick("analogy", "example")], [])), "");
  const own = [pick("analogy", "example"), pick("analogy", "definition"), pick("analogy", "step_by_step")];
  const line = coachStyleLine(own, studentScores(own, []));
  assertStringIncludes(line, '"analogy"');
  assertStringIncludes(line, "everyday analogy");
  const summary = await preferenceSummary(fakeStore({ picks: own }).store, "u1");
  assertEquals(summary.preferred_style, "analogy");
  assertEquals((summary.ranking as Json[])[0], { style: "analogy", score: (summary.ranking as Json[])[0].score, wins: 3, losses: 0 });
});
