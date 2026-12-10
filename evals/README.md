# Quiz generator evaluation

Run the offline checks from the repository root.

```sh
uv run python -m evals.quiz_generator evals/fixtures/quiz_example_outputs.json
```

Each case in [quiz_cases.json](fixtures/quiz_cases.json) has a synthetic excerpt, a
prompt, a topic ID, and accepted answers. Give the generator only the excerpt,
prompt, and topic ID. The evaluator uses the accepted answers to score its output.

Save one quiz question per case ID in a JSON object. Match the shape of
[quiz_example_outputs.json](fixtures/quiz_example_outputs.json) with a `topic_id`,
`stem`, at least two distinct `choices`, and a zero-based `answer_index`. Run the same
command with your output file. The evaluator reports which cases failed and exits
with a nonzero status if any case failed.

To score the real generator (W3-06), set the staging `GEMINI_API_KEY` in your shell and run:

```sh
uv run python -m evals.quiz_generator --generate --save quiz_outputs.json
```

It sends only each case's excerpt, prompt and topic ID, saves the questions it got back and scores them.
Do not commit `quiz_outputs.json` if it holds anything but the synthetic fixtures.

Answer matching uses the shared evaluation normalizer to ignore punctuation
and common Arabic spelling variants. Read the stem and distractors against the
excerpt when reviewing question quality.

# Lecture summary evaluation

Score saved summaries, one per case ID in
[lecture_summary_cases.json](fixtures/lecture_summary_cases.json), shaped like
[lecture_summary_example_outputs.json](fixtures/lecture_summary_example_outputs.json):

```sh
uv run python -m evals.lecture_summary evals/fixtures/lecture_summary_example_outputs.json
```

Score the real generator instead (needs `GEMINI_API_KEY`; use the staging key only):

```sh
uv run python -m evals.lecture_summary --generate --save summary_outputs.json
```

A case passes when it has one to four distinct points, each excerpt is copied verbatim
from the chunk it cites, and every chunk cited in the case's `expected` summary is cited.
