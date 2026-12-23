-- 0011_course_invites.sql: class invite links (gap F28).
-- Each course gets one shareable invite code. A member asks for it (it is made on first use),
-- shares studycoach://app/join/<code> or the bare code, and a classmate who opens it joins the
-- course. The API calls these functions with the service role after verifying the student's
-- token, like api_enqueue_lecture, so students never read this table directly.

begin;

create table public.course_invites (
    course_id   integer primary key references public.courses (course_id) on delete cascade,
    code        text not null unique check (code ~ '^[A-HJ-NP-Z2-9]{8}$'),
    created_by  uuid references public.users (user_id) on delete set null,
    created_at  timestamptz not null default now()
);

alter table public.course_invites enable row level security;
revoke all on public.course_invites from public, anon, authenticated;
grant select, insert on public.course_invites to service_role;

-- Eight characters from 32 letters and digits that are hard to confuse (no I, O, 0 or 1).
-- Bytes come from gen_random_uuid(), skipping the two bytes that hold the UUID version and
-- variant bits; 256 is a multiple of 32, so every character is equally likely.
create function private.new_invite_code() returns text
language sql volatile set search_path = '' as $$
    select string_agg(
        substr('ABCDEFGHJKLMNPQRSTUVWXYZ23456789', get_byte(b, i) % 32 + 1, 1), '' order by i
    )
    from (select uuid_send(gen_random_uuid()) as b) as r,
        unnest(array[0, 1, 2, 3, 4, 5, 9, 10]) as i;
$$;

-- The course's invite, made on first use. Only a member of the course may get it.
create function public.api_course_invite(p_user_id uuid, p_course_id integer) returns jsonb
language plpgsql security invoker set search_path = '' as $$
declare
    v_code text;
begin
    if not exists (
        select 1
        from public.course_members as m
        where m.user_id = p_user_id and m.course_id = p_course_id
    ) then
        raise sqlstate 'PT403' using message = 'Course membership required';
    end if;

    for attempt in 1..5 loop
        select i.code into v_code from public.course_invites as i where i.course_id = p_course_id;
        exit when v_code is not null;
        begin
            insert into public.course_invites (course_id, code, created_by)
            values (p_course_id, private.new_invite_code(), p_user_id)
            on conflict (course_id) do nothing;
        exception when unique_violation then
            null; -- another course already has this code; draw again
        end;
    end loop;

    if v_code is null then
        raise sqlstate 'PT503' using message = 'Could not create an invite';
    end if;
    return jsonb_build_object('course_id', p_course_id, 'code', v_code);
end;
$$;

-- The course an invite code opens, for the "join this course?" screen. Codes are matched
-- without regard to case, spaces or dashes, so a code typed by hand still works.
create function public.api_invite_course(p_code text) returns jsonb
language plpgsql stable security invoker set search_path = '' as $$
declare
    v_row jsonb;
begin
    select jsonb_build_object(
        'invite_code', i.code,
        'course_id', c.course_id,
        'code', c.code,
        'name', c.name,
        'name_ar', c.name_ar,
        'description', c.description
    )
    into v_row
    from public.course_invites as i
    join public.courses as c on c.course_id = i.course_id
    where i.code = upper(regexp_replace(coalesce(p_code, ''), '[\s-]', '', 'g'));

    if v_row is null then
        raise sqlstate 'PT404' using message = 'Invite not found';
    end if;
    return v_row;
end;
$$;

revoke all on function private.new_invite_code() from public, anon, authenticated;
revoke all on function public.api_course_invite(uuid, integer) from public, anon, authenticated;
revoke all on function public.api_invite_course(text) from public, anon, authenticated;
grant usage on schema private to service_role;
grant execute on function private.new_invite_code() to service_role;
grant execute on function public.api_course_invite(uuid, integer) to service_role;
grant execute on function public.api_invite_course(text) to service_role;

commit;
