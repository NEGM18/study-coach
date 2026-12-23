-- Topic mastery history (0021): every new mastery value is kept, whoever writes it.
-- Runs in a transaction that is rolled back, so it leaves no rows behind.

begin;

insert into auth.users (id) values ('00000000-0000-0000-0000-0000000000f1'), ('00000000-0000-0000-0000-0000000000f2');
insert into public.courses (course_id, code, name) values (931, 'T931', 'History course');
insert into public.course_topics (topic_id, course_id, name) values (9311, 931, 'Deadlocks');

do $$
declare
    v_student constant uuid := '00000000-0000-0000-0000-0000000000f1';
begin
    insert into public.topic_mastery (user_id, topic_id, mastery) values (v_student, 9311, 0.2);
    -- The worker's upsert: a conflict turns into an update.
    insert into public.topic_mastery (user_id, topic_id, mastery) values (v_student, 9311, 0.31)
        on conflict (user_id, topic_id) do update set mastery = excluded.mastery, updated_at = now();
    update public.topic_mastery set mastery = 0.38 where user_id = v_student and topic_id = 9311;
    -- Same value again: no new point.
    update public.topic_mastery set mastery = 0.38, updated_at = now() where user_id = v_student;
    assert (select array_agg(round(mastery::numeric, 2) order by history_id)
            from public.topic_mastery_history where user_id = v_student) = array[0.20, 0.31, 0.38],
        'history keeps each new value in order';
    insert into public.topic_mastery (user_id, topic_id, mastery)
        values ('00000000-0000-0000-0000-0000000000f2', 9311, 0.9);
end;
$$;

set local role authenticated;
do $$ begin perform set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000000f1', true); end $$;
do $$
begin
    assert (select count(*) from public.topic_mastery_history) = 3, 'a student reads only their own history';
end;
$$;
reset role;

rollback;
