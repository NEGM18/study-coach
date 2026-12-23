-- 0024_profile_university.sql: the student's university and faculty on the profile (audit row 22,
-- slide profile: "Mansoura University · Faculty of Engineering"). Free text the student types, so it
-- works for any university; the app shows it under the name. Safe to run twice.

begin;

alter table public.users add column if not exists university text not null default '';
alter table public.users add column if not exists faculty text not null default '';

do $$
begin
    alter table public.users add constraint users_university_length check (char_length(university) <= 120);
exception when duplicate_object then
    null;
end;
$$;

do $$
begin
    alter table public.users add constraint users_faculty_length check (char_length(faculty) <= 120);
exception when duplicate_object then
    null;
end;
$$;

commit;
