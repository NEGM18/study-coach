-- Per-question hint, explanation and source for quiz feedback (audit row 8).
-- The quiz screen shows a hint before the student answers, then explains why the
-- right answer is right and points to the exact part of the lecture it comes from
-- ("read this part, Lecture 6 · 27:15", or the slide number for slide lectures).
--   hint:        one short nudge that does not give the answer away (sent with the question)
--   explanation: why the correct choice is right (sent only after the student answers)
--   chunk_id:    the lecture excerpt the question was written from
-- All three are null for questions written before this migration; the app then
-- falls back to the on-demand explanations (0010) and a generic source line.
-- Re-runnable: every step checks first.

begin;

alter table public.quiz_questions
    add column if not exists hint text check (hint is null or length(hint) <= 300),
    add column if not exists explanation text check (explanation is null or length(explanation) <= 1000),
    add column if not exists chunk_id text references public.lecture_chunks (chunk_id) on delete set null;

create index if not exists quiz_questions_chunk_idx on public.quiz_questions (chunk_id);

comment on column public.quiz_questions.hint is
    'Short nudge shown before answering; must not reveal the answer';
comment on column public.quiz_questions.explanation is
    'Why answer_index is right; returned only after the student answers';
comment on column public.quiz_questions.chunk_id is
    'Lecture excerpt the question was written from; the app links to its time or slide';

commit;
