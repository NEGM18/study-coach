-- 0023_invite_expiry_counts.sql: class invite links work for 7 days and show the class's size
-- (audit row 20, slides setup/InviteValid and setup/InviteExpired: "38 students · 7 lectures",
-- "links work 7 days", an expired screen).
--
-- A course keeps one invite. When it has expired, the next member who asks for the course's link
-- gets a fresh code that works for 7 more days; the old code is kept as previous_code so a
-- classmate who opens the old link sees "this invite expired" instead of "not found".
-- Safe to run twice.

begin;

alter table public.course_invites add column if not exists expires_at timestamptz;
alter table public.course_invites add column if not exists previous_code text;
alter table public.course_invites add column if not exists previous_expires_at timestamptz;
update public.course_invites set expires_at = created_at + interval '7 days' where expires_at is null;
alter table public.course_invites
    alter column expires_at set default now() + interval '7 days',
    alter column expires_at set not null;
create index if not exists course_invites_previous_code_idx on public.course_invites (previous_code);
grant update on public.course_invites to service_role;

-- How long a new or renewed invite works.
create or replace function private.invite_lifetime() returns interval
language sql immutable set search_path = '' as $$
    select interval '7 days';
$$;

-- The course's invite, made on first use and renewed once it has expired. Only a member may get it.
create or replace function public.api_course_invite(p_user_id uuid, p_course_id integer) returns jsonb
language plpgsql security invoker set search_path = '' as $$
declare
    v_code text;
    v_expires timestamptz;
begin
    if not exists (
        select 1
        from public.course_members as m
        where m.user_id = p_user_id and m.course_id = p_course_id
    ) then
        raise sqlstate 'PT403' using message = 'Course membership required';
    end if;

    for attempt in 1..5 loop
        select i.code, i.expires_at into v_code, v_expires
        from public.course_invites as i where i.course_id = p_course_id;
        exit when v_code is not null and v_expires > now();
        begin
            if v_code is null then
                insert into public.course_invites (course_id, code, created_by, expires_at)
                values (p_course_id, private.new_invite_code(), p_user_id, now() + private.invite_lifetime())
                on conflict (course_id) do nothing;
            else
                update public.course_invites
                set previous_code = code,
                    previous_expires_at = expires_at,
                    code = private.new_invite_code(),
                    created_by = p_user_id,
                    created_at = now(),
                    expires_at = now() + private.invite_lifetime()
                where course_id = p_course_id and code = v_code;
            end if;
        exception when unique_violation then
            null; -- another course already has this code; draw again
        end;
        v_code := null;
    end loop;

    if v_code is null then
        raise sqlstate 'PT503' using message = 'Could not create an invite';
    end if;
    return jsonb_build_object('course_id', p_course_id, 'code', v_code, 'expires_at', v_expires);
end;
$$;

-- The course an invite code opens, with the class's size, for the "join this course?" screen.
-- An expired code (current or the one before it) answers PT410, an unknown one PT404.
create or replace function public.api_invite_course(p_code text) returns jsonb
language plpgsql stable security invoker set search_path = '' as $$
declare
    v_code text := upper(regexp_replace(coalesce(p_code, ''), '[\s-]', '', 'g'));
    v_invite public.course_invites;
    v_row jsonb;
begin
    select i.* into v_invite from public.course_invites as i where i.code = v_code;
    if v_invite.course_id is null then
        if exists (select 1 from public.course_invites as i where i.previous_code = v_code) then
            raise sqlstate 'PT410' using message = 'Invite expired';
        end if;
        raise sqlstate 'PT404' using message = 'Invite not found';
    end if;
    if v_invite.expires_at <= now() then
        raise sqlstate 'PT410' using message = 'Invite expired';
    end if;

    select jsonb_build_object(
        'invite_code', v_invite.code,
        'course_id', c.course_id,
        'code', c.code,
        'name', c.name,
        'name_ar', c.name_ar,
        'description', c.description,
        'expires_at', v_invite.expires_at,
        'student_count', (
            select count(*) from public.course_members as m
            where m.course_id = c.course_id and m.role = 'student'
        ),
        'lecture_count', (
            select count(*) from public.lectures as l
            where l.course_id = c.course_id and l.status = 'done'
        )
    )
    into v_row
    from public.courses as c
    where c.course_id = v_invite.course_id;
    return v_row;
end;
$$;

revoke all on function private.invite_lifetime() from public, anon, authenticated;
revoke all on function public.api_course_invite(uuid, integer) from public, anon, authenticated;
revoke all on function public.api_invite_course(text) from public, anon, authenticated;
grant execute on function private.invite_lifetime() to service_role;
grant execute on function public.api_course_invite(uuid, integer) to service_role;
grant execute on function public.api_invite_course(text) to service_role;

commit;
