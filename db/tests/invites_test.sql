-- Class invite links (0011, 0023): 7-day links, renewal after expiry, class size, expired vs not found.
-- Runs in a transaction that is rolled back, so it leaves no rows behind.

begin;

insert into auth.users (id) values
    ('00000000-0000-0000-0000-0000000000a1'),
    ('00000000-0000-0000-0000-0000000000a2'),
    ('00000000-0000-0000-0000-0000000000a3');
insert into public.courses (course_id, code, name) values (931, 'T931', 'Invite course');
insert into public.course_members (course_id, user_id, role) values
    (931, '00000000-0000-0000-0000-0000000000a1', 'student'),
    (931, '00000000-0000-0000-0000-0000000000a2', 'student'),
    (931, '00000000-0000-0000-0000-0000000000a3', 'admin');
insert into public.lectures (course_id, title, source_type, storage_path, status) values
    (931, 'L1', 'pdf', '931/1.pdf', 'done'),
    (931, 'L2', 'pdf', '931/2.pdf', 'done'),
    (931, 'L3', 'pdf', '931/3.pdf', 'failed');

do $$
declare
    v_invite jsonb;
    v_again jsonb;
    v_preview jsonb;
    v_renewed jsonb;
    v_state text;
begin
    v_invite := public.api_course_invite('00000000-0000-0000-0000-0000000000a1', 931);
    assert (v_invite ->> 'expires_at')::timestamptz between now() + interval '6 days 23 hours'
        and now() + interval '7 days 1 hour', 'a new invite works for 7 days';
    v_again := public.api_course_invite('00000000-0000-0000-0000-0000000000a2', 931);
    assert v_again ->> 'code' = v_invite ->> 'code', 'a live invite is reused';

    v_preview := public.api_invite_course(lower(v_invite ->> 'code'));
    assert (v_preview ->> 'student_count')::int = 2, 'counts students, not admins';
    assert (v_preview ->> 'lecture_count')::int = 2, 'counts ready lectures only';
    assert v_preview ? 'expires_at', 'the preview says when the link stops working';

    -- The link runs out.
    update public.course_invites set expires_at = now() - interval '1 minute' where course_id = 931;
    begin
        perform public.api_invite_course(v_invite ->> 'code');
        raise exception 'an expired invite must not open';
    exception when sqlstate 'PT410' then
        null;
    end;

    -- The next member who shares the course gets a fresh code; the old one still reads as expired.
    v_renewed := public.api_course_invite('00000000-0000-0000-0000-0000000000a2', 931);
    assert v_renewed ->> 'code' <> v_invite ->> 'code', 'an expired invite is renewed with a new code';
    assert (v_renewed ->> 'expires_at')::timestamptz > now() + interval '6 days', 'the new code works 7 days';
    perform public.api_invite_course(v_renewed ->> 'code');
    begin
        perform public.api_invite_course(v_invite ->> 'code');
        raise exception 'the old code must read as expired';
    exception when sqlstate 'PT410' then
        null;
    end;

    begin
        perform public.api_invite_course('ZZZZZZZZ');
        raise exception 'an unknown code must not open';
    exception when sqlstate 'PT404' then
        null;
    end;

    begin
        perform public.api_course_invite('00000000-0000-0000-0000-0000000000a9', 931);
        raise exception 'a non-member must not get the invite';
    exception when sqlstate 'PT403' then
        null;
    end;
end;
$$;

rollback;
