-- Shared processing for a class (gap F10): when a student uploads a lecture file that a classmate in the
-- same course already uploaded, the app reuses the first upload's lecture (transcript, summary, quiz and
-- flashcards) instead of storing and processing the same file again. It is ready at once when the first
-- upload is done, or follows the same job while it is still being processed.
--
-- Only the lecture's content is shared. Quiz attempts, topic mastery and study plans stay per student
-- (they are keyed by user_id), so each student keeps their own progress on a shared lecture.
--
-- A duplicate is the exact same file (SHA-256 of its bytes) in the same course with the same source type.
-- A lecture whose processing failed is never reused, so uploading the file again starts a fresh job.

begin;

alter table public.lectures
    add column content_sha256 text check (content_sha256 ~ '^[0-9a-f]{64}$');

create index lectures_course_content_idx on public.lectures (course_id, content_sha256)
    where content_sha256 is not null;

-- Every student who uploaded a lecture's file, so a shared lecture still counts as theirs (for example
-- in fair-use limits: only the first upload, is_first, costs processing).
create table public.lecture_uploads (
    lecture_id   integer not null references public.lectures (lecture_id) on delete cascade,
    user_id      uuid not null references public.users (user_id) on delete cascade,
    is_first     boolean not null default false,
    uploaded_at  timestamptz not null default now(),
    primary key (lecture_id, user_id)
);

create index lecture_uploads_user_idx on public.lecture_uploads (user_id, uploaded_at desc);

insert into public.lecture_uploads (lecture_id, user_id, is_first, uploaded_at)
select l.lecture_id, l.uploaded_by, true, l.created_at
from public.lectures as l
where l.uploaded_by is not null
on conflict do nothing;

alter table public.lecture_uploads enable row level security;

revoke all on public.lecture_uploads from public, anon, authenticated;
grant select on public.lecture_uploads to authenticated;
grant select, insert, update, delete on public.lecture_uploads to service_role;

create policy lecture_uploads_read_own on public.lecture_uploads
    for select to authenticated using (user_id = (select auth.uid()));

-- The class's earlier upload of this exact file, shared with p_user_id, or null when there is none.
-- Called before the file is stored, so a duplicate is never uploaded to Storage at all.
create function public.api_share_lecture(
    p_user_id uuid,
    p_course_id integer,
    p_source_type text,
    p_content_sha256 text
) returns jsonb
language plpgsql security invoker set search_path = '' as $$
declare
    v_lecture public.lectures%rowtype;
    v_job_id bigint;
begin
    if not exists (
        select 1 from public.course_members as m where m.user_id = p_user_id and m.course_id = p_course_id
    ) then
        raise sqlstate 'PT403' using message = 'Course membership required';
    end if;
    if p_content_sha256 is null or p_content_sha256 !~ '^[0-9a-f]{64}$' then
        return null;
    end if;

    -- Two classmates uploading the same file at the same moment get one lecture, not two.
    perform pg_advisory_xact_lock(hashtextextended(p_course_id::text || ':' || p_content_sha256, 0));

    select l.* into v_lecture
    from public.lectures as l
    where l.course_id = p_course_id
      and l.content_sha256 = p_content_sha256
      and l.source_type = p_source_type
      and l.status <> 'failed'
    order by l.lecture_id
    limit 1;
    if not found then
        return null;
    end if;

    insert into public.lecture_uploads (lecture_id, user_id) values (v_lecture.lecture_id, p_user_id)
    on conflict do nothing;

    select j.job_id into v_job_id
    from public.jobs as j
    where j.lecture_id = v_lecture.lecture_id
    order by j.created_at desc, j.job_id desc
    limit 1;

    return jsonb_build_object(
        'lecture_id', v_lecture.lecture_id,
        'job_id', v_job_id,
        'status', v_lecture.status,
        'title', v_lecture.title,
        'is_shared', true,
        'is_own_upload', v_lecture.uploaded_by is not distinct from p_user_id
    );
end;
$$;

-- api_enqueue_lecture with the file's hash: shares the class's earlier upload when one exists (a race with a
-- classmate's upload of the same file), otherwise stores a new lecture and its job as before.
-- When is_shared is true the caller removes the file it just stored at p_storage_path.
create function public.api_enqueue_lecture_shared(
    p_user_id uuid,
    p_course_id integer,
    p_title text,
    p_source_type text,
    p_storage_path text,
    p_content_sha256 text
) returns jsonb
language plpgsql security invoker set search_path = '' as $$
declare
    v_shared jsonb;
    v_lecture_id integer;
    v_status text;
    v_job_id bigint;
begin
    v_shared := public.api_share_lecture(p_user_id, p_course_id, p_source_type, p_content_sha256);
    if v_shared is not null then
        return v_shared;
    end if;

    insert into public.lectures (course_id, uploaded_by, title, source_type, storage_path, content_sha256)
    values (
        p_course_id, p_user_id, p_title, p_source_type, p_storage_path,
        case when p_content_sha256 ~ '^[0-9a-f]{64}$' then p_content_sha256 end
    )
    returning lecture_id, status into v_lecture_id, v_status;

    insert into public.lecture_uploads (lecture_id, user_id, is_first) values (v_lecture_id, p_user_id, true);

    insert into public.jobs (job_type, lecture_id, created_by)
    values (
        case when p_source_type = 'audio' then 'lecture_audio' else 'lecture_slides' end,
        v_lecture_id,
        p_user_id
    )
    returning job_id into v_job_id;

    return jsonb_build_object(
        'lecture_id', v_lecture_id, 'job_id', v_job_id, 'status', v_status, 'title', p_title,
        'is_shared', false, 'is_own_upload', true
    );
end;
$$;

-- The worker saves the hash of lectures stored before this migration (or by an older API) when it reads
-- their file, so later uploads of the same file are shared too.
create function public.worker_set_lecture_hash(p_lecture_id integer, p_content_sha256 text) returns void
language sql security invoker set search_path = '' as $$
    update public.lectures
    set content_sha256 = p_content_sha256
    where lecture_id = p_lecture_id and content_sha256 is null and p_content_sha256 ~ '^[0-9a-f]{64}$';
$$;

revoke all on function public.api_share_lecture(uuid, integer, text, text) from public, anon, authenticated;
revoke all on function public.api_enqueue_lecture_shared(uuid, integer, text, text, text, text)
    from public, anon, authenticated;
revoke all on function public.worker_set_lecture_hash(integer, text) from public, anon, authenticated;
grant execute on function public.api_share_lecture(uuid, integer, text, text) to service_role;
grant execute on function public.api_enqueue_lecture_shared(uuid, integer, text, text, text, text) to service_role;
grant execute on function public.worker_set_lecture_hash(integer, text) to service_role;

commit;
