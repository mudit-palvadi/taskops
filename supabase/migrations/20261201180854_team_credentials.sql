-- 0006 — team credentials replace the anonymous join code
-- The admin creates the auth user; the participant app logs in with the team
-- handle and password. login_email is synthetic and never receives mail.

alter table public.teams drop column join_code;

alter table public.teams
  add column auth_uid uuid not null unique
    references auth.users (id) on delete cascade,
  add column login_name text not null unique,
  add column login_email text not null unique;
