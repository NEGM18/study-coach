-- Quiz hint, explanation and source excerpt (0018). Rolled back, so it leaves no rows behind.

begin;

insert into public.courses (course_id, code, name) values (911, 'T911', 'Quiz feedback course');
insert into public.course_topics (topic_id, course_id, name) values (9111, 911, 'Deadlocks');
insert into public.lectures (lecture_id, course_id, title, source_type, storage_path, status)
    values (91101, 911, 'Lecture 6', 'audio', '911/l6.m4a', 'done');
insert into public.lecture_chunks (chunk_id, course_id, lecture_id, text, start_s, end_s)
    values ('l91101_000', 911, 91101, 'A deadlock needs four conditions.', 1635, 1660);

do $$
declare
    v_id integer;
begin
    insert into public.quiz_questions (course_id, topic_id, lecture_id, stem, choices, answer_index, hint, explanation, chunk_id)
    values (911, 9111, 91101, 'How many conditions?', '["Two", "Four"]', 1,
            'Count what the professor lists.', 'The lecture lists four conditions.', 'l91101_000')
    returning question_id into v_id;

    assert (select chunk_id from public.quiz_questions where question_id = v_id) = 'l91101_000',
        'the question keeps its source excerpt';

    -- Re-processing replaces the excerpts: the question stays, without a source.
    delete from public.lecture_chunks where chunk_id = 'l91101_000';
    assert (select chunk_id from public.quiz_questions where question_id = v_id) is null,
        'deleting the excerpt clears the source, not the question';

    begin
        update public.quiz_questions set hint = repeat('x', 301) where question_id = v_id;
        raise exception 'a hint over 300 characters should be refused';
    exception when check_violation then null;
    end;

    -- Old questions have no feedback at all.
    insert into public.quiz_questions (course_id, topic_id, stem, choices, answer_index)
    values (911, 9111, 'Old question', '["a", "b"]', 0);
end $$;

rollback;
