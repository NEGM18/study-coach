-- Self-consistency check of quiz answer keys (gap F18).
-- answer_agreement: share of independent model answers that chose the stored
-- answer_index (0..1). Null for questions written before the check, or when the
-- check could not run. Questions that failed the check are never saved.

begin;

alter table public.quiz_questions
    add column answer_agreement real
        check (answer_agreement is null or (answer_agreement >= 0 and answer_agreement <= 1));

comment on column public.quiz_questions.answer_agreement is
    'Share of self-consistency samples that chose answer_index (0..1); null = not checked';

commit;
