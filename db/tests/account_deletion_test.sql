-- Account deletion (DELETE /me): deleting the auth user must remove every per-student row and
-- keep class material. Catches a new table that would block the delete or keep a student's data.
-- Runs in a transaction that is rolled back, so it leaves no rows behind.

begin;

insert into auth.users (id) values
    ('00000000-0000-0000-0000-0000000000e1'),  -- the student who deletes their account
    ('00000000-0000-0000-0000-0000000000e2');  -- a classmate
insert into public.courses (course_id, code, name) values (921, 'T921', 'Delete course');
insert into public.course_topics (topic_id, course_id, name) values (9211, 921, 'Topic one');
insert into public.course_members (course_id, user_id) values
    (921, '00000000-0000-0000-0000-0000000000e1'),
    (921, '00000000-0000-0000-0000-0000000000e2');
insert into public.lectures (lecture_id, course_id, uploaded_by, title, source_type, storage_path)
    values (9211, 921, '00000000-0000-0000-0000-0000000000e1', 'Shared', 'pdf', '921/shared.pdf');
insert into public.lecture_uploads (lecture_id, user_id, is_first)
    values (9211, '00000000-0000-0000-0000-0000000000e1', true);
insert into public.topic_mastery (user_id, topic_id, mastery)
    values ('00000000-0000-0000-0000-0000000000e1', 9211, 0.4);
insert into public.exam_dates (user_id, course_id, exam_on)
    values ('00000000-0000-0000-0000-0000000000e1', 921, current_date + 10);
insert into public.study_sessions (user_id, course_id, source, source_key, studied_on)
    values ('00000000-0000-0000-0000-0000000000e1', 921, 'lecture', '9211', current_date);

do $$
declare
    v_student constant uuid := '00000000-0000-0000-0000-0000000000e1';
begin
    delete from auth.users where id = v_student;
    assert not exists (select 1 from public.users where user_id = v_student), 'profile row is gone';
    assert not exists (select 1 from public.course_members where user_id = v_student), 'membership is gone';
    assert not exists (select 1 from public.lecture_uploads where user_id = v_student), 'upload record is gone';
    assert not exists (select 1 from public.topic_mastery where user_id = v_student), 'mastery is gone';
    assert not exists (select 1 from public.exam_dates where user_id = v_student), 'exam date is gone';
    assert not exists (select 1 from public.study_sessions where user_id = v_student), 'study days are gone';
    assert (select uploaded_by from public.lectures where lecture_id = 9211) is null,
        'the class keeps the lecture, without the uploader';
    assert exists (select 1 from public.course_members where course_id = 921), 'the classmate stays';
end;
$$;

rollback;
