-- 0013_security_indexes_constraints.sql
--
-- Brings the repo in line with study-coach-dev. This SQL was applied there on 2026-12-13 as migration
-- "0008_security_indexes_constraints" (version 20261213135243) but never committed. Everything below the
-- divider is that migration, unchanged except that the last policy (storage.objects) is wrapped in a check
-- so the file also applies on plain Postgres, where there is no storage schema.
--
-- What it does: least-privilege grants on the core tables and their identity sequences, 12 foreign-key
-- indexes, a check that every quiz question has 2+ choices and an answer_index inside them, a
-- concurrency-safe api_record_quiz_attempt (attempt_order may be null and is then filled in), the
-- api_init_study_plan RPC the Edge Function calls (no other migration defines it), and four tightened
-- read policies (lecture_summaries, study_plan_items, jobs, storage lectures bucket).
--
-- Safe to re-run: grants and revokes are idempotent, indexes use IF NOT EXISTS, the constraint is added only
-- if missing, functions use CREATE OR REPLACE, and each policy is dropped and re-created in the same
-- transaction. On study-coach-dev it changes nothing (live definitions match this file as of 2026-12-23).
-- On study-coach-staging it adds what is missing (no quiz_questions row there breaks the new check).
--
-- Order: needs only objects from 0001-0007. None of 0008-0012 grants on the ten tables below, so the
-- REVOKE ALL here does not undo their work.
-- ---------------------------------------------------------------------------------------------------------

-- 0008_security_indexes_constraints.sql

-- 1. Least-privilege table & sequence grants
revoke all on table
    public.users,
    public.courses,
    public.course_members,
    public.course_topics,
    public.lectures,
    public.lecture_chunks,
    public.quiz_questions,
    public.quiz_attempts,
    public.topic_mastery,
    public.jobs
from public, anon, authenticated;

grant select, insert, update on public.users to authenticated;
grant select on public.courses to authenticated;
grant select, insert on public.course_members to authenticated;
grant select on public.course_topics to authenticated;
grant select on public.lectures to authenticated;
grant select on public.lecture_chunks to authenticated;
grant select on public.quiz_questions to authenticated;
grant select, insert on public.quiz_attempts to authenticated;
grant select on public.topic_mastery to authenticated;
grant select on public.jobs to authenticated;

grant select, insert, update, delete on table
    public.users,
    public.courses,
    public.course_members,
    public.course_topics,
    public.lectures,
    public.lecture_chunks,
    public.quiz_questions,
    public.quiz_attempts,
    public.topic_mastery,
    public.jobs
to service_role;

revoke all on sequence
    public.lectures_lecture_id_seq,
    public.quiz_questions_question_id_seq,
    public.quiz_attempts_attempt_id_seq,
    public.jobs_job_id_seq
from public, anon, authenticated;

grant usage, select on sequence public.quiz_attempts_attempt_id_seq to authenticated;
grant usage, select, update on sequence
    public.lectures_lecture_id_seq,
    public.quiz_questions_question_id_seq,
    public.quiz_attempts_attempt_id_seq,
    public.jobs_job_id_seq
to service_role;

-- 2. Missing FK covering indexes (12 total)
create index if not exists course_members_user_idx on public.course_members (user_id);
create index if not exists jobs_created_by_idx on public.jobs (created_by);
create index if not exists jobs_lecture_idx on public.jobs (lecture_id);
create index if not exists lecture_chunks_course_idx on public.lecture_chunks (course_id);
create index if not exists lecture_chunks_topic_idx on public.lecture_chunks (topic_id);
create index if not exists lectures_course_idx on public.lectures (course_id);
create index if not exists lectures_uploaded_by_idx on public.lectures (uploaded_by);
create index if not exists quiz_attempts_question_idx on public.quiz_attempts (question_id);
create index if not exists quiz_attempts_topic_idx on public.quiz_attempts (topic_id);
create index if not exists quiz_questions_course_idx on public.quiz_questions (course_id);
create index if not exists quiz_questions_topic_idx on public.quiz_questions (topic_id);
create index if not exists topic_mastery_topic_idx on public.topic_mastery (topic_id);

-- 3. quiz_questions integrity constraint
do $$
begin
    if not exists (
        select 1
        from pg_constraint
        where conrelid = 'public.quiz_questions'::regclass
          and conname = 'quiz_questions_choices_and_answer_check'
    ) then
        alter table public.quiz_questions
            add constraint quiz_questions_choices_and_answer_check
            check (
                case
                    when jsonb_typeof(choices) = 'array' then
                        jsonb_array_length(choices) >= 2
                        and answer_index >= 0
                        and answer_index < jsonb_array_length(choices)
                    else false
                end
            );
    end if;
end $$;

-- 4. Concurrency-safe auto attempt_order RPC
create or replace function public.api_record_quiz_attempt(
    p_user_id uuid,
    p_question_id integer,
    p_attempt_order integer,
    p_selected_index integer,
    p_response_time_ms integer,
    p_attempt_count integer,
    p_hint_count integer
) returns jsonb
language plpgsql security invoker set search_path = '' as $$
declare
    v_course_id integer;
    v_topic_id integer;
    v_choices jsonb;
    v_answer_index integer;
    v_is_correct boolean;
    v_attempt_order integer;
    v_attempt_id bigint;
    v_job_id bigint;
begin
    select q.course_id, q.topic_id, q.choices, q.answer_index
    into v_course_id, v_topic_id, v_choices, v_answer_index
    from public.quiz_questions as q
    join public.course_members as m on m.course_id = q.course_id
    where q.question_id = p_question_id and m.user_id = p_user_id;

    if not found then
        raise sqlstate 'PT404' using message = 'Question not found';
    end if;

    if jsonb_typeof(v_choices) is distinct from 'array' then
        raise sqlstate 'PT422' using message = 'Question choices are unavailable';
    end if;
    if p_selected_index is null or p_selected_index < 0 or p_selected_index >= jsonb_array_length(v_choices) then
        raise sqlstate 'PT422' using message = 'Selected answer is out of range';
    end if;
    if (p_attempt_order is not null and p_attempt_order < 1)
        or p_response_time_ms <= 0
        or p_attempt_count is null or p_attempt_count < 1
        or p_hint_count is null or p_hint_count < 0 then
        raise sqlstate 'PT422' using message = 'Invalid quiz attempt';
    end if;

    perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtext('quiz_attempts:' || p_user_id::text));

    if p_attempt_order is null then
        select coalesce(max(a.attempt_order), 0) + 1
        into v_attempt_order
        from public.quiz_attempts as a
        where a.user_id = p_user_id;
    else
        v_attempt_order := p_attempt_order;
    end if;

    v_is_correct := p_selected_index = v_answer_index;

    insert into public.quiz_attempts (
        user_id, topic_id, question_id, attempt_order, is_correct, response_time_ms, attempt_count, hint_count
    )
    values (
        p_user_id, v_topic_id, p_question_id, v_attempt_order, v_is_correct,
        p_response_time_ms, p_attempt_count, p_hint_count
    )
    on conflict (user_id, attempt_order) do nothing
    returning attempt_id into v_attempt_id;

    if not found then
        raise sqlstate 'PT409' using message = 'Attempt order already exists';
    end if;

    insert into public.jobs (job_type, created_by, payload)
    values (
        'quiz_attempt',
        p_user_id,
        jsonb_build_object(
            'attempt_id', v_attempt_id, 'topic_id', v_topic_id,
            'question_id', p_question_id, 'course_id', v_course_id
        )
    )
    returning job_id into v_job_id;

    return jsonb_build_object(
        'attempt_id', v_attempt_id, 'topic_id', v_topic_id, 'question_id', p_question_id,
        'attempt_order', v_attempt_order, 'is_correct', v_is_correct, 'job_id', v_job_id
    );
end;
$$;

revoke all on function public.api_record_quiz_attempt(uuid, integer, integer, integer, integer, integer, integer)
    from public, anon, authenticated;
grant execute on function public.api_record_quiz_attempt(uuid, integer, integer, integer, integer, integer, integer)
    to service_role;

-- 5. Deterministic cold-start study plan RPC
create or replace function public.api_init_study_plan(
    p_user_id uuid,
    p_course_id integer
) returns integer
language plpgsql security invoker set search_path = '' as $$
declare
    v_inserted integer := 0;
begin
    if not exists (
        select 1
        from public.course_members as m
        where m.user_id = p_user_id and m.course_id = p_course_id
    ) then
        raise sqlstate 'PT403' using message = 'Course membership required';
    end if;

    perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtext(p_user_id::text), p_course_id);

    if exists (
        select 1
        from public.study_plan_items as i
        join public.course_topics as t on t.topic_id = i.topic_id
        where i.user_id = p_user_id and t.course_id = p_course_id
    ) then
        return 0;
    end if;

    insert into public.study_plan_items (user_id, topic_id, position, action, minutes, mastery)
    select
        p_user_id,
        t.topic_id,
        row_number() over (order by t.topic_id),
        'assess',
        10,
        null
    from public.course_topics as t
    where t.course_id = p_course_id
      and lower(btrim(t.name)) <> 'other'
    on conflict (user_id, topic_id) do nothing;

    get diagnostics v_inserted = row_count;
    return v_inserted;
end;
$$;

revoke all on function public.api_init_study_plan(uuid, integer) from public, anon, authenticated;
grant execute on function public.api_init_study_plan(uuid, integer) to service_role;

-- 6. Harden & optimize RLS policies
drop policy if exists summaries_read_members on public.lecture_summaries;
create policy summaries_read_members on public.lecture_summaries
    for select to authenticated
    using (
        exists (
            select 1
            from public.lectures as l
            where l.lecture_id = lecture_summaries.lecture_id
              and private.is_course_member(l.course_id)
        )
    );

drop policy if exists study_plan_read_own on public.study_plan_items;
create policy study_plan_read_own on public.study_plan_items
    for select to authenticated
    using (
        user_id = (select auth.uid())
        and exists (
            select 1
            from public.course_topics as t
            where t.topic_id = study_plan_items.topic_id
              and private.is_course_member(t.course_id)
        )
    );

drop policy if exists jobs_read_own on public.jobs;
create policy jobs_read_own on public.jobs
    for select to authenticated
    using (
        created_by = (select auth.uid())
        or (
            lecture_id is not null
            and exists (
                select 1
                from public.lectures as l
                where l.lecture_id = jobs.lecture_id
                  and private.is_course_member(l.course_id)
            )
        )
    );

-- (Repo change: wrapped in a check so the migration also runs on plain Postgres in db/tests, which has no
-- storage schema. On Supabase it does exactly what the live statement did.)
do $$
begin
    if to_regclass('storage.objects') is not null then
        execute 'drop policy if exists lectures_storage_read_members on storage.objects';
        execute $policy$
            create policy lectures_storage_read_members on storage.objects
                for select to authenticated
                using (
                    bucket_id = 'lectures'
                    and (storage.foldername(name))[1] ~ '^[0-9]+$'
                    and private.is_course_member(((storage.foldername(name))[1])::integer)
                )
        $policy$;
    end if;
end $$;
