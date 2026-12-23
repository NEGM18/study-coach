-- Flashcard reviews (0019): one row per student and card, read only by that student.
-- Runs in a transaction that is rolled back, so it leaves no rows behind.

begin;

insert into auth.users (id) values
    ('00000000-0000-0000-0000-0000000000d1'),
    ('00000000-0000-0000-0000-0000000000d2');
insert into public.courses (course_id, code, name) values (911, 'T911', 'Cards course');
insert into public.course_members (course_id, user_id) values
    (911, '00000000-0000-0000-0000-0000000000d1'),
    (911, '00000000-0000-0000-0000-0000000000d2');
insert into public.lectures (lecture_id, course_id, title, source_type, storage_path)
    values (9111, 911, 'Deadlocks', 'pdf', '911/deadlocks.pdf');
insert into public.flashcards (card_id, course_id, lecture_id, position, front, back) values
    (91111, 911, 9111, 1, 'What is a deadlock?', 'Processes waiting on each other forever.'),
    (91112, 911, 9111, 2, 'Name one condition', 'Mutual exclusion.');

insert into public.flashcard_reviews (user_id, card_id, lecture_id, box, is_known, due_on) values
    ('00000000-0000-0000-0000-0000000000d1', 91111, 9111, 1, false, current_date + 1),
    ('00000000-0000-0000-0000-0000000000d2', 91111, 9111, 2, true, current_date + 3);

do $$
begin
    begin
        insert into public.flashcard_reviews (user_id, card_id, lecture_id, box, is_known, due_on)
        values ('00000000-0000-0000-0000-0000000000d1', 91111, 9111, 1, true, current_date);
        raise exception 'a second review row for the same student and card should fail';
    exception when unique_violation then null;
    end;
    begin
        insert into public.flashcard_reviews (user_id, card_id, lecture_id, box, is_known, due_on)
        values ('00000000-0000-0000-0000-0000000000d1', 91112, 9111, 6, true, current_date);
        raise exception 'box 6 should fail';
    exception when check_violation then null;
    end;
end;
$$;

-- A student reads only their own picks.
set local role authenticated;
set local request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000d1';
do $$
begin
    assert (select count(*) from public.flashcard_reviews) = 1, 'student sees only their own review';
    assert (select box from public.flashcard_reviews) = 1, 'and it is their row';
    begin
        insert into public.flashcard_reviews (user_id, card_id, lecture_id, box, is_known, due_on)
        values ('00000000-0000-0000-0000-0000000000d1', 91112, 9111, 1, true, current_date);
        raise exception 'students write through the API only';
    exception when insufficient_privilege then null;
    end;
end;
$$;
reset role;

-- A deck made again (cards deleted) or a deleted account takes the reviews with it.
do $$
begin
    delete from auth.users where id = '00000000-0000-0000-0000-0000000000d2';
    assert (select count(*) from public.flashcard_reviews) = 1, 'deleted student''s reviews are gone';
    delete from public.flashcards where card_id = 91111;
    assert (select count(*) from public.flashcard_reviews) = 0, 'reviews of a deleted card are gone';
end;
$$;

rollback;
