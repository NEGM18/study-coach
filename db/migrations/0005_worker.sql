-- Issue #38. Worker queue calls; only the service role (the worker) may run them.

begin;

-- Take the oldest pending job, or nothing. `skip locked` lets several workers run without taking the same job.
create function public.worker_claim_job() returns setof public.jobs
language sql security invoker set search_path = '' as $$
    update public.jobs
    set status = 'running', tries = tries + 1, updated_at = now(), error = null
    where job_id = (
        select job_id
        from public.jobs
        where status = 'pending'
        order by created_at, job_id
        for update skip locked
        limit 1
    )
    returning *;
$$;

-- Replace a lecture's chunks and mark it done, in one transaction, so the app never sees half a lecture.
create function public.worker_save_lecture_chunks(p_lecture_id integer, p_chunks jsonb) returns integer
language plpgsql security invoker set search_path = '' as $$
declare
    v_count integer;
begin
    if jsonb_typeof(p_chunks) is distinct from 'array' then
        raise exception 'p_chunks must be a JSON array';
    end if;
    delete from public.lecture_chunks where lecture_id = p_lecture_id;
    insert into public.lecture_chunks (
        chunk_id, course_id, lecture_id, text, slide_no, lang, topic_id, topic_confidence, start_s, end_s
    )
    select c.chunk_id, c.course_id, p_lecture_id, c.text, c.slide_no, c.lang, c.topic_id,
           c.topic_confidence, c.start_s, c.end_s
    from jsonb_to_recordset(p_chunks) as c(
        chunk_id text, course_id integer, text text, slide_no integer, lang text, topic_id integer,
        topic_confidence real, start_s real, end_s real
    );
    get diagnostics v_count = row_count;
    update public.lectures set status = 'done' where lecture_id = p_lecture_id;
    return v_count;
end;
$$;

revoke all on function public.worker_claim_job() from public, anon, authenticated;
revoke all on function public.worker_save_lecture_chunks(integer, jsonb) from public, anon, authenticated;
grant execute on function public.worker_claim_job() to service_role;
grant execute on function public.worker_save_lecture_chunks(integer, jsonb) to service_role;

commit;
