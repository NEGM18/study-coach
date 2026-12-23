-- Shared processing for a class (0013): one lecture per file per course, progress kept per student.
-- Runs in a transaction that is rolled back, so it leaves no rows behind.

begin;

insert into auth.users (id) values
    ('00000000-0000-0000-0000-00000000000a'),  -- Student A uploads first
    ('00000000-0000-0000-0000-00000000000b'),  -- Student B, same course, same file
    ('00000000-0000-0000-0000-00000000000c');  -- Student C, another course
insert into public.courses (course_id, code, name) values (901, 'T901', 'Test course'), (902, 'T902', 'Other course');
insert into public.course_topics (topic_id, course_id, name) values (9011, 901, 'Topic one');
insert into public.course_members (course_id, user_id) values
    (901, '00000000-0000-0000-0000-00000000000a'),
    (901, '00000000-0000-0000-0000-00000000000b'),
    (902, '00000000-0000-0000-0000-00000000000c');

create temporary table results (name text primary key, value jsonb) on commit drop;

do $$
declare
    v_hash text := repeat('ab', 32);
    v_first jsonb;
    v_second jsonb;
    v_again jsonb;
    v_other_course jsonb;
    v_slides jsonb;
begin
    -- Nothing to share before the first upload.
    assert public.api_share_lecture('00000000-0000-0000-0000-00000000000b', 901, 'audio', v_hash) is null,
        'no lecture should be shared before anyone uploads it';

    v_first := public.api_enqueue_lecture_shared(
        '00000000-0000-0000-0000-00000000000a', 901, 'Lecture 3', 'audio', '901/a.m4a', v_hash);
    assert (v_first ->> 'is_shared')::boolean = false, 'the first upload is a new lecture';
    assert (v_first ->> 'job_id') is not null, 'the first upload gets a processing job';

    -- Student B uploads the same file: same lecture and job, no new job.
    v_second := public.api_share_lecture('00000000-0000-0000-0000-00000000000b', 901, 'audio', v_hash);
    assert (v_second ->> 'lecture_id') = (v_first ->> 'lecture_id'), 'B gets A''s lecture';
    assert (v_second ->> 'job_id') = (v_first ->> 'job_id'), 'B follows A''s job';
    assert (v_second ->> 'is_shared')::boolean, 'B''s upload is marked shared';
    assert not (v_second ->> 'is_own_upload')::boolean, 'B did not upload it first';
    assert (v_second ->> 'title') = 'Lecture 3', 'B sees the class''s title';
    assert (select count(*) from public.jobs where lecture_id = (v_first ->> 'lecture_id')::int) = 1,
        'the file is processed once';

    -- A race: B's enqueue after storing the file also finds A's lecture.
    v_again := public.api_enqueue_lecture_shared(
        '00000000-0000-0000-0000-00000000000b', 901, 'My copy', 'audio', '901/b.m4a', v_hash);
    assert (v_again ->> 'lecture_id') = (v_first ->> 'lecture_id'), 'a racing upload shares too';
    assert (select count(*) from public.lectures where course_id = 901) = 1, 'one lecture in the course';
    assert (select count(*) from public.lecture_uploads where lecture_id = (v_first ->> 'lecture_id')::int) = 2,
        'both students are recorded as uploaders';
    assert (select count(*) from public.lecture_uploads where is_first) = 1, 'only A''s upload is the first';

    -- A re-uploading their own file is told it is theirs.
    assert (public.api_share_lecture('00000000-0000-0000-0000-00000000000a', 901, 'audio', v_hash)
        ->> 'is_own_upload')::boolean, 'A''s own re-upload is marked as theirs';

    -- Not shared across courses, or between an audio file and slides with the same bytes.
    v_other_course := public.api_enqueue_lecture_shared(
        '00000000-0000-0000-0000-00000000000c', 902, 'Lecture 3', 'audio', '902/c.m4a', v_hash);
    assert not (v_other_course ->> 'is_shared')::boolean, 'another course processes its own copy';
    v_slides := public.api_enqueue_lecture_shared(
        '00000000-0000-0000-0000-00000000000a', 901, 'Slides', 'slides', '901/s.pptx', v_hash);
    assert not (v_slides ->> 'is_shared')::boolean, 'a different source type is a different lecture';

    insert into results values ('first', v_first);
end;
$$;

-- A failed lecture is never reused: uploading the file again starts a fresh job.
do $$
declare
    v_hash text := repeat('cd', 32);
    v_failed jsonb;
    v_retry jsonb;
begin
    v_failed := public.api_enqueue_lecture_shared(
        '00000000-0000-0000-0000-00000000000a', 901, 'Broken', 'pdf', '901/x.pdf', v_hash);
    update public.lectures set status = 'failed' where lecture_id = (v_failed ->> 'lecture_id')::int;
    v_retry := public.api_enqueue_lecture_shared(
        '00000000-0000-0000-0000-00000000000b', 901, 'Broken', 'pdf', '901/y.pdf', v_hash);
    assert not (v_retry ->> 'is_shared')::boolean, 'a failed lecture is processed again, not shared';
    assert (v_retry ->> 'lecture_id') <> (v_failed ->> 'lecture_id'), 'the retry is a new lecture';
end;
$$;

-- Non-members cannot share, and a missing or malformed hash never matches.
do $$
begin
    begin
        perform public.api_share_lecture('00000000-0000-0000-0000-00000000000c', 901, 'audio', repeat('ab', 32));
        assert false, 'a non-member must not get a course''s lecture';
    exception when sqlstate 'PT403' then null;
    end;
    assert public.api_share_lecture('00000000-0000-0000-0000-00000000000b', 901, 'audio', null) is null,
        'no hash, no sharing';
    assert public.api_share_lecture('00000000-0000-0000-0000-00000000000b', 901, 'audio', 'not-a-hash') is null,
        'a malformed hash never matches';
end;
$$;

-- Each student's progress on the shared lecture stays their own.
do $$
declare
    v_lecture integer := ((select value from results where name = 'first') ->> 'lecture_id')::int;
    v_question integer;
begin
    insert into public.quiz_questions (course_id, lecture_id, topic_id, stem, choices, answer_index)
    values (901, v_lecture, 9011, 'Q?', '["x", "y"]'::jsonb, 0)
    returning question_id into v_question;
    insert into public.quiz_attempts (user_id, topic_id, question_id, attempt_order, is_correct)
    values ('00000000-0000-0000-0000-00000000000a', 9011, v_question, 1, true),
           ('00000000-0000-0000-0000-00000000000b', 9011, v_question, 1, false);
    insert into public.topic_mastery (user_id, topic_id, mastery) values
        ('00000000-0000-0000-0000-00000000000a', 9011, 0.8),
        ('00000000-0000-0000-0000-00000000000b', 9011, 0.3);
end;
$$;

-- What student B sees through Row Level Security.
set local role authenticated;
do $$ begin perform set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000000b', true); end $$;
do $$
begin
    assert (select count(*) from public.lectures where course_id = 901) >= 1, 'B sees the shared lecture';
    assert (select count(*) from public.quiz_questions where course_id = 901) = 1, 'B sees its quiz';
    assert (select count(*) from public.quiz_attempts) = 1, 'B sees only their own attempt';
    assert (select bool_and(not is_correct) from public.quiz_attempts), 'and it is B''s answer, not A''s';
    assert (select mastery from public.topic_mastery where topic_id = 9011) = 0.3::real, 'B keeps their own mastery';
    assert (select count(*) from public.lecture_uploads) = 2, 'B sees only their own uploads';
    assert (select bool_and(user_id = (select auth.uid())) from public.lecture_uploads), 'uploads are B''s rows';
end;
$$;
reset role;

-- The worker fills in a missing hash once, and never overwrites one.
do $$
declare
    v_lecture integer;
begin
    insert into public.lectures (course_id, uploaded_by, title, source_type, storage_path)
    values (901, '00000000-0000-0000-0000-00000000000a', 'Old', 'pdf', '901/old.pdf')
    returning lecture_id into v_lecture;
    perform public.worker_set_lecture_hash(v_lecture, repeat('ef', 32));
    perform public.worker_set_lecture_hash(v_lecture, repeat('12', 32));
    assert (select content_sha256 from public.lectures where lecture_id = v_lecture) = repeat('ef', 32),
        'the first hash is kept';
end;
$$;

rollback;
