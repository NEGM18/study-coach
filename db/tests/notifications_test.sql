-- Notifications (0016): lecture ready/failed, plan updated after a quiz answer, exam soon.
-- Runs in a transaction that is rolled back, so it leaves no rows behind.

begin;

insert into auth.users (id) values
    ('00000000-0000-0000-0000-0000000000d1'),  -- uploads first
    ('00000000-0000-0000-0000-0000000000d2'),  -- uploads the same file (shared lecture)
    ('00000000-0000-0000-0000-0000000000d3');  -- in the course, uploads nothing
insert into public.courses (course_id, code, name) values (961, 'N961', 'Notify course');
insert into public.course_topics (topic_id, course_id, name) values
    (9611, 961, 'Deadlocks'), (9612, 961, 'Scheduling'), (9613, 961, 'Paging');
insert into public.course_members (course_id, user_id) values
    (961, '00000000-0000-0000-0000-0000000000d1'),
    (961, '00000000-0000-0000-0000-0000000000d2'),
    (961, '00000000-0000-0000-0000-0000000000d3');

do $$
declare
    v_d1 uuid := '00000000-0000-0000-0000-0000000000d1';
    v_d2 uuid := '00000000-0000-0000-0000-0000000000d2';
    v_d3 uuid := '00000000-0000-0000-0000-0000000000d3';
    v_hash text := repeat('cd', 32);
    v_lecture integer;
    v_items jsonb;
    v_seen jsonb;
    v_note public.notifications%rowtype;
begin
    -- ------------------------------------------------------------ lecture ready / failed
    v_lecture := (public.api_enqueue_lecture_shared(v_d1, 961, 'Lecture 7', 'audio', '961/a.m4a', v_hash)
        ->> 'lecture_id')::integer;
    perform public.api_share_lecture(v_d2, 961, 'audio', v_hash);
    assert (select count(*) from public.notifications where lecture_id = v_lecture) = 0,
        'no notice while the lecture is pending';

    update public.lectures set status = 'processing' where lecture_id = v_lecture;
    assert (select count(*) from public.notifications where lecture_id = v_lecture) = 0,
        'no notice while it is processing';

    update public.lectures set status = 'failed' where lecture_id = v_lecture;
    assert (select count(*) from public.notifications where lecture_id = v_lecture and kind = 'lecture_failed') = 2,
        'both uploaders hear that processing failed';
    update public.notifications set read_at = now() where lecture_id = v_lecture;

    -- Processed again and failed again: the failed notice comes back unread, not twice.
    update public.lectures set status = 'processing' where lecture_id = v_lecture;
    update public.lectures set status = 'failed' where lecture_id = v_lecture;
    assert (select count(*) from public.notifications where lecture_id = v_lecture and kind = 'lecture_failed') = 2,
        'a second failure reuses the notice';
    assert (select count(*) from public.notifications where lecture_id = v_lecture and read_at is null) = 2,
        'and makes it unread again';

    update public.lectures set status = 'processing' where lecture_id = v_lecture;
    update public.lectures set status = 'done' where lecture_id = v_lecture;
    assert (select count(*) from public.notifications where lecture_id = v_lecture and kind = 'lecture_ready') = 2,
        'both uploaders hear the lecture is ready';
    assert not exists (select 1 from public.notifications where user_id = v_d3),
        'a classmate who did not upload the file gets no lecture notice';
    select * into v_note from public.notifications where user_id = v_d1 and kind = 'lecture_ready';
    assert v_note.course_id = 961 and v_note.data ->> 'lecture_title' = 'Lecture 7',
        'the notice carries the course and the lecture title';

    update public.lectures set status = 'done' where lecture_id = v_lecture;
    assert (select count(*) from public.notifications where kind = 'lecture_ready' and lecture_id = v_lecture) = 2,
        'saving done twice says ready once';

    -- A student who left the course is not told.
    delete from public.course_members where course_id = 961 and user_id = v_d2;
    insert into public.lectures (course_id, uploaded_by, title, source_type, storage_path, status)
    values (961, v_d2, 'Left course', 'pdf', '961/b.pdf', 'done');
    assert not exists (select 1 from public.notifications where data ->> 'lecture_title' = 'Left course'),
        'no notice for a lecture of a course the student left';

    -- ------------------------------------------------------------ plan updated
    perform public.api_init_study_plan(v_d3, 961);
    v_items := '[{"topic_id": 9611, "position": 1, "action": "practice", "minutes": 20, "mastery": 0.4},
                 {"topic_id": 9612, "position": 2, "action": "assess", "minutes": 10, "mastery": null},
                 {"topic_id": 9613, "position": 3, "action": "assess", "minutes": 10, "mastery": null}]';
    perform public.worker_save_mastery_and_plan(v_d3, 961, 9611, 0.4, '{}'::jsonb, v_items);
    select * into v_note from public.notifications where user_id = v_d3 and kind = 'plan_updated';
    assert found, 'a changed plan writes a notice';
    assert v_note.data ->> 'topic_name' = 'Deadlocks', 'the notice names the quiz topic';
    assert v_note.data ->> 'action' = 'practice' and (v_note.data ->> 'position')::int = 1,
        'the notice says the topic''s new step';
    update public.notifications set read_at = now() where notification_id = v_note.notification_id;

    -- Same plan again (only the mastery moved): no new notice, and the read one stays read.
    select jsonb_object_agg(topic_id, updated_at) into v_seen from public.topic_mastery where user_id = v_d3;
    v_items := jsonb_set(v_items, '{0,mastery}', '0.45');
    perform public.worker_save_mastery_and_plan(v_d3, 961, 9611, 0.45, v_seen, v_items);
    assert (select count(*) from public.notifications where user_id = v_d3 and kind = 'plan_updated') = 1,
        'an unchanged plan writes nothing';
    assert (select read_at is not null from public.notifications where user_id = v_d3 and kind = 'plan_updated'),
        'an unchanged plan leaves the notice read';

    -- A real change later the same day updates today's notice and makes it unread.
    select jsonb_object_agg(topic_id, updated_at) into v_seen from public.topic_mastery where user_id = v_d3;
    v_items := '[{"topic_id": 9612, "position": 1, "action": "practice", "minutes": 20, "mastery": 0.3},
                 {"topic_id": 9611, "position": 2, "action": "practice", "minutes": 20, "mastery": 0.45},
                 {"topic_id": 9613, "position": 3, "action": "assess", "minutes": 10, "mastery": null}]';
    perform public.worker_save_mastery_and_plan(v_d3, 961, 9612, 0.3, v_seen, v_items);
    assert (select count(*) from public.notifications where user_id = v_d3 and kind = 'plan_updated') = 1,
        'one plan notice per course per day';
    select * into v_note from public.notifications where user_id = v_d3 and kind = 'plan_updated';
    assert v_note.read_at is null and v_note.data ->> 'topic_name' = 'Scheduling',
        'the day''s notice now tells the latest change, unread';
    assert (v_note.data ->> 'previous_position')::int = 2, 'it keeps where the topic was before';

    -- ------------------------------------------------------------ exam soon
    insert into public.exam_dates (user_id, course_id, exam_on) values (v_d3, 961, date '2027-01-10');
    assert public.api_sync_exam_notifications(v_d3, date '2026-12-20') = 0, 'nothing 21 days before';
    assert public.api_sync_exam_notifications(v_d3, date '2027-01-04') = 1, 'a notice 6 days before';
    assert public.api_sync_exam_notifications(v_d3, date '2027-01-05') = 0, 'not again the next day';
    assert public.api_sync_exam_notifications(v_d3, date '2027-01-08') = 1, 'a new one 2 days before';
    assert public.api_sync_exam_notifications(v_d3, date '2027-01-09') = 1, 'and the day before';
    assert public.api_sync_exam_notifications(v_d3, date '2027-01-10') = 1, 'and on the day';
    assert public.api_sync_exam_notifications(v_d3, date '2027-01-11') = 0, 'nothing after the exam';
    assert (select data ->> 'exam_on' from public.notifications where user_id = v_d3 and kind = 'exam_soon' limit 1)
        = '2027-01-10', 'the notice keeps the exam day';

    -- Moving the exam drops its unread notices and starts over.
    update public.exam_dates set exam_on = date '2027-01-20' where user_id = v_d3;
    perform public.api_sync_exam_notifications(v_d3, date '2027-01-15');
    assert (select count(*) from public.notifications
            where user_id = v_d3 and kind = 'exam_soon' and data ->> 'exam_on' = '2027-01-10') = 0,
        'unread notices of the old date are gone';
    assert (select count(*) from public.notifications
            where user_id = v_d3 and kind = 'exam_soon' and data ->> 'exam_on' = '2027-01-20') = 1,
        'a notice for the new date';
end;
$$;

-- RLS: a student reads only their own notices.
set local role authenticated;
do $$ begin perform set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000000d3', true); end $$;
do $$
begin
    assert (select count(*) from public.notifications) > 0, 'a student reads their own notices';
    assert not exists (select 1 from public.notifications where user_id <> auth.uid()),
        'and nobody else''s';
end;
$$;
do $$
begin
    begin
        insert into public.notifications (user_id, kind, dedupe_key)
        values ('00000000-0000-0000-0000-0000000000d3', 'exam_soon', 'forged');
        assert false, 'a student must not write notices';
    exception when insufficient_privilege then
        null;
    end;
end;
$$;
reset role;

rollback;
