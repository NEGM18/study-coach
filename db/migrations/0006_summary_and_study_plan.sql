-- W3-02. Store cited lecture summaries and each student's current plan.

begin;

create table public.lecture_summaries (
    lecture_id integer primary key references public.lectures (lecture_id) on delete cascade,
    points jsonb not null check (
        case when jsonb_typeof(points) = 'array' then jsonb_array_length(points) between 1 and 4
             else false end
    ),
    updated_at timestamptz not null default now()
);

create table public.study_plan_items (
    user_id uuid not null references public.users (user_id) on delete cascade,
    topic_id integer not null references public.course_topics (topic_id) on delete cascade,
    position integer not null check (position > 0),
    action text not null check (action in ('assess', 'practice', 'review')),
    minutes integer not null check (minutes > 0),
    mastery real check (mastery between 0 and 1),
    updated_at timestamptz not null default now(),
    primary key (user_id, topic_id),
    check ((action = 'assess') = (mastery is null))
);

create index study_plan_items_topic_idx on public.study_plan_items (topic_id);
create index quiz_questions_lecture_idx on public.quiz_questions (lecture_id, question_id);

alter table public.lecture_summaries enable row level security;
alter table public.study_plan_items enable row level security;

revoke all on public.lecture_summaries, public.study_plan_items from public, anon, authenticated;
grant select on public.lecture_summaries, public.study_plan_items to authenticated;
grant select, insert, update, delete on public.lecture_summaries, public.study_plan_items to service_role;

-- The referenced lecture and topic already enforce course membership through RLS.
create policy summaries_read_members on public.lecture_summaries
    for select to authenticated using (
        exists (select 1 from public.lectures l where l.lecture_id = lecture_summaries.lecture_id)
    );

create policy study_plan_read_own on public.study_plan_items
    for select to authenticated using (
        user_id = (select auth.uid())
        and exists (select 1 from public.course_topics t where t.topic_id = study_plan_items.topic_id)
    );

commit;
