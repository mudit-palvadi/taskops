begin;

create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(8);

create temp table admin_ids (
  admin_uid uuid,
  team_uid uuid,
  event_id uuid,
  team_id uuid
) on commit drop;

insert into admin_ids default values;

insert into auth.users (
  instance_id, id, aud, role, email, encrypted_password,
  email_confirmed_at, raw_app_meta_data, raw_user_meta_data,
  created_at, updated_at
) values
(
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'admin-test@taskops.test',
  extensions.crypt('Admin-2026', extensions.gen_salt('bf')),
  now(), '{"role":"admin"}'::jsonb, '{}'::jsonb, now(), now()
),
(
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'admin-team@taskops.test',
  extensions.crypt('Team-2026', extensions.gen_salt('bf')),
  now(), '{"role":"team"}'::jsonb, '{}'::jsonb, now(), now()
);

update admin_ids
set admin_uid = (select id from auth.users where email = 'admin-test@taskops.test'),
    team_uid = (select id from auth.users where email = 'admin-team@taskops.test');

insert into public.events (name, phase, timezone)
values ('Admin Test', 'lobby', 'UTC')
returning id;

update admin_ids set event_id = (select id from public.events where name = 'Admin Test');

insert into public.teams (event_id, name, login_name, login_email, auth_uid, color)
select event_id, 'Admin Team', 'admin team', 'admin-team@teams.taskops.example',
       team_uid, '#3FA9F5'
from admin_ids;

update admin_ids set team_id = (select id from public.teams where name = 'Admin Team');

insert into public.staff (auth_uid, role, display_name)
select admin_uid, 'admin', 'Test Admin' from admin_ids;

select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select admin_uid from admin_ids), 'role', 'authenticated')::text,
  true
);

create temp table phase1 as
select public.rpc_admin_set_phase(
  (select event_id from admin_ids), 'live', 'start'
) as j;

select is((
  select phase::text from public.events
  where id = (select event_id from admin_ids)
), 'live', 'admin moves the phase');

select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select team_uid from admin_ids), 'role', 'authenticated')::text,
  true
);

select throws_ok(
  format('select public.rpc_admin_set_phase(%L, %L)',
    (select event_id from admin_ids), 'frozen'),
  'P0001', 'not_admin', 'teams cannot set the phase'
);

select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select admin_uid from admin_ids), 'role', 'authenticated')::text,
  true
);

create temp table correction as
select public.rpc_admin_correct_points(
  (select team_id from admin_ids), 50, 'make-up'
) as j;

select is((
  select points_cached from public.teams
  where id = (select team_id from admin_ids)
), 50, 'correction updates the cache');

select is((
  select delta from public.score_ledger
  where team_id = (select team_id from admin_ids)
), 50, 'correction writes the ledger');

select throws_ok(
  format('select public.rpc_admin_correct_points(%L, 1, %L)',
    (select team_id from admin_ids), '  '),
  'P0001', 'reason_required', 'corrections need a reason'
);

select public.rpc_admin_grant_imposter(
  (select team_id from admin_ids), 'test'
);

select ok((
  select is_imposter from public.teams
  where id = (select team_id from admin_ids)
), 'grant marks the imposter');

select is((
  select count(*)::int from public.audit_log where action like 'admin.%'
), 3, 'admin calls are audited');

select is((
  select count(*)::int from public.broadcast_outbox
  where event_id = (select event_id from admin_ids)
), 4, 'phase and team changes broadcast');

select * from finish();
rollback;
