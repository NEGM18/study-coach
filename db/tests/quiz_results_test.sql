-- Finished quizzes (0022): one row per quiz key, totals per course. Rolled back.

begin;

insert into auth.users (id) values ('00000000-0000-0000-0000-0000000000d1');
insert into public.courses (course_id, code, name) values (921, 'T921', 'History course'), (922, 'T922', 'Other');

do $$
declare
    v_user uuid := '00000000-0000-0000-0000-0000000000d1';
    v_totals record;
begin
    insert into public.quiz_results (user_id, course_id, title, question_count, correct_count, source_key)
    values (v_user, 921, 'Lecture 6', 5, 4, 'lecture-6-1'),
           (v_user, 921, 'Lecture 7', 10, 6, 'lecture-7-1'),
           (v_user, 922, 'Other', 4, 1, 'course-922-1');

    -- The same quiz sent twice keeps one row.
    insert into public.quiz_results (user_id, course_id, title, question_count, correct_count, source_key)
    values (v_user, 921, 'Lecture 6', 5, 4, 'lecture-6-1')
    on conflict (user_id, source_key) do nothing;

    select * into v_totals from public.api_quiz_totals(v_user);
    assert v_totals.quiz_count = 3, 'three quizzes in all';
    assert v_totals.question_count = 19 and v_totals.correct_count = 11, 'totals over every course';

    select * into v_totals from public.api_quiz_totals(v_user, 921);
    assert v_totals.quiz_count = 2 and v_totals.correct_count = 10, 'totals for one course';

    select * into v_totals from public.api_quiz_totals('00000000-0000-0000-0000-0000000000ff');
    assert v_totals.quiz_count = 0 and v_totals.question_count = 0, 'zeros for a student with none';

    begin
        insert into public.quiz_results (user_id, course_id, question_count, correct_count, source_key)
        values (v_user, 921, 3, 4, 'bad');
        raise exception 'more right answers than questions should be refused';
    exception when check_violation then null;
    end;
end $$;

rollback;
