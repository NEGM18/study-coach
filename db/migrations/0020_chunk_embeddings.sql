-- Tutor retrieval by meaning (presentation prompt table, Lectures 2 and 4).
--
-- The tutor turns each lecture excerpt into a Gemini embedding once and keeps it
-- here, then sends the excerpts closest in meaning to the student's question
-- (supabase/functions/api/retrieval.ts). Vectors are written lazily by the API
-- the first time a course is asked about. A re-read lecture replaces its chunks,
-- and the cascade drops their old vectors.
--
-- Plain real[] (no pgvector): the API ranks one course's excerpts in memory.
-- Written and read only by the API with the service role.

begin;

create table public.chunk_embeddings (
    chunk_id    text not null references public.lecture_chunks (chunk_id) on delete cascade,
    model       text not null check (length(model) between 1 and 80),
    embedding   real[] not null check (cardinality(embedding) between 1 and 3072),
    updated_at  timestamptz not null default now(),
    primary key (chunk_id, model)
);

alter table public.chunk_embeddings enable row level security;

revoke all on public.chunk_embeddings from public, anon, authenticated;
grant select, insert, update, delete on public.chunk_embeddings to service_role;

commit;
