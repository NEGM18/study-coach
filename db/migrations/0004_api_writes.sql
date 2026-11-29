-- Issue #37. Keep each API write and its worker job in the same transaction.

begin;

create function public.api_enqueue_lecture(
    p_user_id uuid,
    p_course_id integer,
    p_title text,
    p_source_type text,
    p_storage_path text
) returns jsonb
language plpgsql security invoker set search_path = '' as $$
declare
    v_lecture_id integer;
    v_status text;
    v_job_id bigint;
begin
    if not exists (
        select 1
        from public.course_members as m
        where m.user_id = p_user_id and m.course_id = p_course_id
    ) then
        raise sqlstate 'PT403' using message = 'Course membership required';
    end if;

    insert into public.lectures (course_id, uploaded_by, title, source_type, storage_path)
    values (p_course_id, p_user_id, p_title, p_source_type, p_storage_path)
    returning lecture_id, status into v_lecture_id, v_status;

    insert into public.jobs (job_type, lecture_id, created_by)
    values (
        case when p_source_type = 'audio' then 'lecture_audio' else 'lecture_slides' end,
        v_lecture_id,
        p_user_id
    )
    returning job_id into v_job_id;

    return jsonb_build_object('lecture_id', v_lecture_id, 'job_id', v_job_id, 'status', v_status);
end;
$$;

create function public.api_record_quiz_attempt(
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
    if p_attempt_order is null or p_attempt_order < 1 or p_response_time_ms <= 0
        or p_attempt_count is null or p_attempt_count < 1 or p_hint_count is null or p_hint_count < 0 then
        raise sqlstate 'PT422' using message = 'Invalid quiz attempt';
    end if;
    v_is_correct := p_selected_index = v_answer_index;

    insert into public.quiz_attempts (
        user_id, topic_id, question_id, attempt_order, is_correct, response_time_ms, attempt_count, hint_count
    )
    values (
        p_user_id, v_topic_id, p_question_id, p_attempt_order, v_is_correct,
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
        'attempt_order', p_attempt_order, 'is_correct', v_is_correct, 'job_id', v_job_id
    );
end;
$$;

revoke all on function public.api_enqueue_lecture(uuid, integer, text, text, text)
    from public, anon, authenticated;
revoke all on function public.api_record_quiz_attempt(uuid, integer, integer, integer, integer, integer, integer)
    from public, anon, authenticated;
grant execute on function public.api_enqueue_lecture(uuid, integer, text, text, text) to service_role;
grant execute on function public.api_record_quiz_attempt(uuid, integer, integer, integer, integer, integer, integer)
    to service_role;

commit;
