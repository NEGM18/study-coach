-- W3-05. Commit each quiz job's mastery update and plan together.

begin;

create function public.worker_save_mastery_and_plan(
    p_user_id uuid, p_course_id integer, p_topic_id integer, p_mastery real,
    p_seen_updates jsonb, p_items jsonb
) returns integer
language plpgsql security invoker set search_path = '' as $$
declare
    v_current jsonb;
    v_seen jsonb;
    v_count integer;
begin
    if jsonb_typeof(p_seen_updates) is distinct from 'object'
       or jsonb_typeof(p_items) is distinct from 'array' then
        raise exception 'Study plan snapshots must be objects and items must be arrays';
    end if;
    if not exists (
        select 1 from public.course_topics t where t.topic_id = p_topic_id and t.course_id = p_course_id
    ) then
        raise exception 'Mastery topic must belong to the study plan course';
    end if;

    -- Serialize quiz jobs for this student and course, and retry if another worker updated the snapshot.
    perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtext(p_user_id::text), p_course_id);
    select coalesce(jsonb_object_agg(m.topic_id, m.updated_at), '{}'::jsonb) into v_current
    from public.topic_mastery m join public.course_topics t using (topic_id)
    where m.user_id = p_user_id and t.course_id = p_course_id;
    select coalesce(jsonb_object_agg(s.key, s.value::timestamptz), '{}'::jsonb) into v_seen
    from jsonb_each_text(p_seen_updates) s;
    if v_current is distinct from v_seen then
        raise exception 'Mastery changed while calculating the study plan' using errcode = '40001';
    end if;

    insert into public.topic_mastery (user_id, topic_id, mastery, updated_at)
    values (p_user_id, p_topic_id, p_mastery, clock_timestamp())
    on conflict (user_id, topic_id) do update
        set mastery = excluded.mastery, updated_at = excluded.updated_at;

    delete from public.study_plan_items i using public.course_topics t
    where i.user_id = p_user_id and i.topic_id = t.topic_id and t.course_id = p_course_id;
    insert into public.study_plan_items (user_id, topic_id, position, action, minutes, mastery)
    select p_user_id, i.topic_id, i.position, i.action, i.minutes, i.mastery
    from jsonb_to_recordset(p_items) as i(topic_id integer, position integer, action text, minutes integer, mastery real)
    join public.course_topics t on t.topic_id = i.topic_id and t.course_id = p_course_id;
    get diagnostics v_count = row_count;
    if v_count <> jsonb_array_length(p_items) then
        raise exception 'Every study plan item must belong to the requested course';
    end if;
    return v_count;
end;
$$;

revoke all on function public.worker_save_mastery_and_plan(uuid, integer, integer, real, jsonb, jsonb)
    from public, anon, authenticated;
grant execute on function public.worker_save_mastery_and_plan(uuid, integer, integer, real, jsonb, jsonb)
    to service_role;

commit;
