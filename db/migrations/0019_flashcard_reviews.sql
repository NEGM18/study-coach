-- 0019_flashcard_reviews.sql — audit row 11: the flashcards screen says "we'll review them
-- tomorrow" about the cards a student marks for review. Keep each student's pick per card, with
-- the day it is due again, so the deck really brings those cards back.
--
-- Spacing is a simple Leitner box: "review again" puts the card in box 1 (due tomorrow);
-- "I know it" moves it up one box (due in 1, 3, 7, 14 or 30 days). The API computes due_on on
-- the student's local day (Africa/Cairo by default), like study_sessions.studied_on.
-- The app writes through the API (service role); students can only read their own rows.

begin;

create table public.flashcard_reviews (
    user_id      uuid not null references public.users (user_id) on delete cascade,
    card_id      integer not null references public.flashcards (card_id) on delete cascade,
    lecture_id   integer not null references public.lectures (lecture_id) on delete cascade,
    box          smallint not null check (box between 1 and 5),
    is_known     boolean not null,
    due_on       date not null,
    review_count integer not null default 1 check (review_count > 0),
    reviewed_at  timestamptz not null default now(),
    primary key (user_id, card_id)
);

create index flashcard_reviews_user_due_idx on public.flashcard_reviews (user_id, due_on);
create index flashcard_reviews_lecture_idx on public.flashcard_reviews (user_id, lecture_id);
create index flashcard_reviews_card_idx on public.flashcard_reviews (card_id);

alter table public.flashcard_reviews enable row level security;

revoke all on public.flashcard_reviews from public, anon, authenticated;
grant select on public.flashcard_reviews to authenticated;
grant select, insert, update, delete on public.flashcard_reviews to service_role;

create policy flashcard_reviews_read_own on public.flashcard_reviews
    for select to authenticated using (user_id = (select auth.uid()));

commit;
