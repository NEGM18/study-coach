import { assert, assertEquals, assertStringIncludes, assertThrows } from "jsr:@std/assert@1";
import rawCatalog from "./catalog.json" with { type: "json" };
import { buildPrompt, CATALOG, checkCatalog, quizExamples, quizPrompt, TEMPERATURE } from "./mod.ts";

Deno.test("every prompt has the same sections, in the shared order", () => {
  const prompt = buildPrompt({
    role: "You tutor.",
    task: "Answer.",
    rules: ["Be short.", false, "", "- Already a bullet."],
    examples: ["Example 1"],
    context: ["Excerpt [0]"],
    format: "Return JSON only.",
  });
  const order = ["## Role", "## Task", "## Rules", "## Examples", "## Context", "## Output format"].map((h) => prompt.indexOf(h));
  assert(order.every((i, n) => i >= 0 && (n === 0 || i > order[n - 1])), prompt);
  assertStringIncludes(prompt, "- Be short.\n- Already a bullet.");
  assert(!prompt.includes("- - "));
});

Deno.test("empty sections are left out, and role, task and format are required", () => {
  const prompt = buildPrompt({ role: "R", task: "T", format: "F", context: "" });
  assert(!prompt.includes("## Rules") && !prompt.includes("## Examples") && !prompt.includes("## Context"));
  assertThrows(() => buildPrompt({ role: "", task: "T", format: "F" }));
  assertThrows(() => buildPrompt({ role: "R", task: "T", format: [] }));
});

Deno.test("summaries are colder than quizzes (one temperature per task)", () => {
  assert(TEMPERATURE.summary < TEMPERATURE.quiz, "summary must be colder than quiz");
  assert(TEMPERATURE.flashcards <= TEMPERATURE.summary + 1e-9);
  assertEquals(TEMPERATURE.topic_tags, 0);
  for (const t of Object.values(TEMPERATURE)) assert(t >= 0 && t <= 2);
});

Deno.test("the quiz prompt carries 2-3 few-shot examples, marked as style only", () => {
  const prompt = quizPrompt("Operating Systems 4", "1: Deadlocks", "[0] A deadlock happens when...", 7);
  assertStringIncludes(prompt, "## Examples");
  const examples = CATALOG.quiz_examples.length;
  assert(examples >= 2 && examples <= 3);
  for (const e of CATALOG.quiz_examples) assertStringIncludes(prompt, e.stem);
  assertStringIncludes(prompt, "never copy their wording or topics");
  assertStringIncludes(prompt, "up to 7 multiple-choice questions");
  // Quiz feedback (#151): every drafted question also carries i, a hint and an explanation.
  assertStringIncludes(prompt, "- hint:");
  assertStringIncludes(prompt, "- explanation:");
  assertStringIncludes(prompt, "i, hint, explanation");
  assert(prompt.indexOf("## Examples") < prompt.indexOf("[0] A deadlock happens"));
});

Deno.test("each example lists its choices and its answer", () => {
  const [intro, first] = quizExamples([{ lang: "en", stem: "S?", choices: ["a", "b", "c", "d"], answer_index: 2, why: "w" }]);
  assertStringIncludes(intro, "style");
  assertStringIncludes(first, "  2) c\n  3) d\nanswer_index: 2");
});

Deno.test("a broken catalog is refused before any prompt is sent", () => {
  const good = structuredClone(rawCatalog);
  checkCatalog(good);
  assertThrows(() => checkCatalog({ ...good, temperatures: { quiz: 3 } }));
  assertThrows(() => checkCatalog({ ...good, sections: ["role", "task"] }));
  assertThrows(() => checkCatalog({ ...good, quiz_examples: good.quiz_examples.slice(0, 1) }));
  const bad = structuredClone(good);
  bad.quiz_examples[0].answer_index = 4;
  assertThrows(() => checkCatalog(bad));
});
