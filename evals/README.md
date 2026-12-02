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

Answer matching uses the shared evaluation normalizer to ignore punctuation
and common Arabic spelling variants. Read the stem and distractors against the
excerpt when reviewing question quality.
