-- chunk_embeddings: one vector per excerpt and model, gone when the excerpt is replaced,
-- and closed to students.
begin;

insert into public.courses (course_id, code, name) values (9201, 'EMB1', 'Embeddings course');
insert into public.lectures (lecture_id, course_id, title, source_type, storage_path)
values (9201, 9201, 'Lecture 1', 'slides', 'emb/lecture1.pdf');
insert into public.lecture_chunks (chunk_id, course_id, lecture_id, text)
values ('l9201_s001', 9201, 9201, 'A deadlock happens when...');

insert into public.chunk_embeddings (chunk_id, model, embedding)
values ('l9201_s001', 'gemini-embedding-001', array[0.1, 0.2, 0.3]::real[]);

do $$
begin
    begin
        insert into public.chunk_embeddings (chunk_id, model, embedding)
        values ('l9201_s001', 'gemini-embedding-001', array[0.5]::real[]);
        raise exception 'a second vector for the same excerpt and model was accepted';
    exception when unique_violation then null;
    end;
    begin
        insert into public.chunk_embeddings (chunk_id, model, embedding) values ('l9201_s001', 'm2', array[]::real[]);
        raise exception 'an empty vector was accepted';
    exception when check_violation then null;
    end;
    if has_table_privilege('authenticated', 'public.chunk_embeddings', 'select') then
        raise exception 'students can read chunk_embeddings';
    end if;
    if has_table_privilege('anon', 'public.chunk_embeddings', 'select') then
        raise exception 'anon can read chunk_embeddings';
    end if;
end $$;

delete from public.lecture_chunks where chunk_id = 'l9201_s001';
do $$
begin
    if exists (select 1 from public.chunk_embeddings where chunk_id = 'l9201_s001') then
        raise exception 'a replaced excerpt kept its vector';
    end if;
end $$;

rollback;
