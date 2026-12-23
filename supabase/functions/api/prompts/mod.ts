// One prompt structure for every Gemini call (Lecture 1 and Lecture 4 of the
// prompt-engineering course, and the presentation's prompt table):
//   Role -> Task -> Rules -> Examples -> Context -> Output format.
// catalog.json holds what the Edge Function and the Python worker share: the
// section order, one temperature per task, the grounding rule and the few-shot
// quiz examples. services/worker/prompts reads the same file.
//
// No Supabase or Gemini imports here, so prompts_test.ts runs without either.

import rawCatalog from "./catalog.json" with { type: "json" };
import { FEEDBACK_RULES } from "../quiz_feedback.ts";

export type Section = "role" | "task" | "rules" | "examples" | "context" | "format";
export type Task = keyof typeof rawCatalog.temperatures;

export type QuizExample = { lang: string; stem: string; choices: string[]; answer_index: number; why: string };

export type Catalog = {
  version: number;
  sections: Section[];
  temperatures: Record<string, number>;
  grounding_rule: string;
  quiz_examples: QuizExample[];
};

const SECTIONS: Section[] = ["role", "task", "rules", "examples", "context", "format"];
const TITLES: Record<Section, string> = {
  role: "Role",
  task: "Task",
  rules: "Rules",
  examples: "Examples",
  context: "Context",
  format: "Output format",
};

/** Throws on a catalog that would send a broken prompt or an out-of-range temperature. */
export function checkCatalog(raw: unknown): Catalog {
  const c = raw as Catalog;
  if (!Array.isArray(c?.sections) || c.sections.length !== SECTIONS.length || !SECTIONS.every((s) => c.sections.includes(s))) {
    throw new Error(`prompt catalog: sections must be exactly ${SECTIONS.join(", ")}`);
  }
  for (const [task, t] of Object.entries(c.temperatures ?? {})) {
    if (typeof t !== "number" || !(t >= 0 && t <= 2)) throw new Error(`prompt catalog: temperature for ${task} must be 0 to 2`);
  }
  if (!String(c.grounding_rule ?? "").trim()) throw new Error("prompt catalog: grounding_rule is empty");
  if (!Array.isArray(c.quiz_examples) || c.quiz_examples.length < 2 || c.quiz_examples.length > 3) {
    throw new Error("prompt catalog: give 2 or 3 quiz examples");
  }
  for (const [n, e] of c.quiz_examples.entries()) {
    const ok = String(e.stem ?? "").trim() && Array.isArray(e.choices) && e.choices.length === 4 &&
      new Set(e.choices).size === 4 && Number.isInteger(e.answer_index) && e.answer_index >= 0 && e.answer_index < 4;
    if (!ok) throw new Error(`prompt catalog: quiz example ${n + 1} needs a stem, 4 distinct choices and answer_index 0-3`);
  }
  return c;
}

export const CATALOG: Catalog = checkCatalog(rawCatalog);

/** The temperature for one task: cold for facts (summaries, tags), warmer for quizzes and the tutor. */
export const TEMPERATURE = CATALOG.temperatures as Record<Task, number>;

export const GROUNDING_RULE = CATALOG.grounding_rule;

export type PromptSpec = {
  role: string;
  task: string | string[];
  /** One rule per entry; empty entries (false, null, "") are dropped so callers can add rules conditionally. */
  rules?: (string | false | null | undefined)[];
  examples?: string[];
  context?: string | (string | false | null | undefined)[];
  format: string | string[];
};

function lines(value: string | (string | false | null | undefined)[] | undefined): string[] {
  if (value === undefined) return [];
  return (Array.isArray(value) ? value : [value]).filter((v): v is string => typeof v === "string" && v.trim() !== "");
}

/** Renders a prompt in the shared section order; a section with nothing in it is left out. */
export function buildPrompt(spec: PromptSpec): string {
  const body: Record<Section, string[]> = {
    role: lines(spec.role),
    task: lines(spec.task),
    rules: lines(spec.rules).map((r) => (r.startsWith("- ") ? r : `- ${r}`)),
    examples: lines(spec.examples),
    context: lines(spec.context),
    format: lines(spec.format),
  };
  if (!body.role.length || !body.task.length || !body.format.length) {
    throw new Error("a prompt needs a role, a task and an output format");
  }
  return CATALOG.sections
    .filter((s) => body[s].length)
    .map((s) => `## ${TITLES[s]}\n${body[s].join("\n")}`)
    .join("\n\n");
}

/** The few-shot block for quiz prompts: 2-3 worked example questions, marked as style only. */
export function quizExamples(examples: QuizExample[] = CATALOG.quiz_examples): string[] {
  return [
    "These example questions show the style wanted. They are not from this lecture: never copy their wording or topics.",
    ...examples.map((e, n) =>
      [
        `Example ${n + 1} (${e.lang}):`,
        `stem: ${e.stem}`,
        ...e.choices.map((c, i) => `  ${i}) ${c}`),
        `answer_index: ${e.answer_index}`,
        `why it is a good question: ${e.why}`,
      ].join("\n")
    ),
  ];
}

/** The quiz-drafting prompt: few-shot examples from prompts/catalog.json, the warmer quiz temperature. */
export function quizPrompt(title: string, topics: string, excerpts: string, count: number): string {
  return buildPrompt({
    role: "You write multiple-choice quiz questions for an Egyptian university student from their own lecture.",
    task: `Write up to ${count} multiple-choice questions on what the excerpts of the university lecture "${title}" actually teach (fewer, or none, if they teach little).`,
    rules: [
      GROUNDING_RULE,
      "Each question has 4 distinct choices with exactly one correct answer, answer_index 0-3, and the topic_id it tests.",
      "Test understanding and application, not a copied sentence; wrong choices are plausible terms or ideas from the same lecture.",
      "Write each question in the language the excerpt it tests is in, keeping English technical terms as the lecturer says them.",
      "Cover different excerpts and topics; no two questions test the same fact.",
      FEEDBACK_RULES,
    ],
    examples: quizExamples(),
    context: ["Topics, one of:", topics, "", "Excerpts:", excerpts],
    format: "JSON questions: topic_id, stem, choices, answer_index, i, hint, explanation. Return JSON only.",
  });
}
