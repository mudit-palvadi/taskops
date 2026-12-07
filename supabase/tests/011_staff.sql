begin;

create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(14);

create temp table staff_ids (
  volunteer_uid uuid,
  admin_uid uuid,
  inactive_uid uuid,
  team_uid uuid,
  event_id uuid,
  station_id uuid
) on commit drop;

insert into staff_ids default values;

insert into auth.users (
  instance_id, id, aud, role, email, encrypted_password,
  email_confirmed_at, raw_app_meta_data, raw_user_meta_data,
  created_at, updated_at
) values
(
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'profile-volunteer@taskops.test',
  extensions.crypt('Volunteer-2026', extensions.gen_salt('bf')),
  now(), '{"role":"volunteer"}'::jsonb, '{}'::jsonb, now(), now()
),
(
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'profile-admin@taskops.test',
  extensions.crypt('Admin-2026', extensions.gen_salt('bf')),
  now(), '{"role":"admin"}'::jsonb, '{}'::jsonb, now(), now()
),
(
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'profile-inactive@taskops.test',
  extensions.crypt('Inactive-2026', extensions.gen_salt('bf')),
  now(), '{"role":"volunteer"}'::jsonb, '{}'::jsonb, now(), now()
),
(
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'profile-team@taskops.test',
  extensions.crypt('Team-2026', extensions.gen_salt('bf')),
  now(), '{"role":"team"}'::jsonb, '{}'::jsonb, now(), now()
);

update staff_ids
set volunteer_uid = (
      select id from auth.users where email = 'profile-volunteer@taskops.test'
    ),
    admin_uid = (
      select id from auth.users where email = 'profile-admin@taskops.test'
    ),
    inactive_uid = (
      select id from auth.users where email = 'profile-inactive@taskops.test'
    ),
    team_uid = (
      select id from auth.users where email = 'profile-team@taskops.test'
    );

insert into public.events (name, phase, timezone)
values ('Staff Profile Test', 'lobby', 'UTC')
returning id;

update staff_ids
set event_id = (select id from public.events where name = 'Staff Profile Test');

insert into public.stations (event_id, name, geom)
select event_id, 'Profile Station',
       extensions.st_point(77.5946, 12.9716)::extensions.geography
from staff_ids;

update staff_ids
set station_id = (select id from public.stations where name = 'Profile Station');

insert into public.staff (auth_uid, role, station_id, display_name)
select volunteer_uid, 'volunteer', station_id, 'Profile Volunteer' from staff_ids;

insert into public.staff (auth_uid, role, display_name)
select admin_uid, 'admin', 'Profile Admin' from staff_ids;

insert into public.staff (auth_uid, role, station_id, display_name, active)
select inactive_uid, 'volunteer', station_id, 'Profile Inactive', false
from staff_ids;

select set_config(
  'request.jwt.claims',
  json_build_object(
    'sub', (select volunteer_uid from staff_ids),
    'role', 'authenticated'
  )::text,
  true
);

select is(
  (select public.rpc_staff_me() ->> 'role'),
  'volunteer',
  'a volunteer gets their role'
);

select is(
  (select public.rpc_staff_me() ->> 'station_name'),
  'Profile Station',
  'a volunteer gets their station name'
);

select is(
  (select (public.rpc_staff_me() ->> 'staff_id')::uuid),
  (select s.id from public.staff s
   where s.auth_uid = (select volunteer_uid from staff_ids)),
  'a volunteer gets their staff id'
);

select is(
  (select public.rpc_staff_me() ->> 'display_name'),
  'Profile Volunteer',
  'a volunteer gets their display name'
);

select is(
  (select (public.rpc_staff_me() ->> 'station_id')::uuid),
  (select station_id from staff_ids),
  'a volunteer gets their station id'
);

select set_config(
  'request.jwt.claims',
  json_build_object(
    'sub', (select admin_uid from staff_ids),
    'role', 'authenticated'
  )::text,
  true
);

select is(
  (select public.rpc_staff_me() ->> 'role'),
  'admin',
  'an admin gets their role'
);

select is(
  (select public.rpc_staff_me() -> 'station_id'),
  'null'::jsonb,
  'an admin has no station'
);

select is(
  (select public.rpc_staff_me() -> 'station_name'),
  'null'::jsonb,
  'an admin has no station name'
);

select is(
  has_function_privilege('authenticated', 'public.rpc_staff_me()', 'EXECUTE'),
  true,
  'authenticated staff can execute the profile RPC'
);

select is(
  has_function_privilege('anon', 'public.rpc_staff_me()', 'EXECUTE'),
  false,
  'anonymous callers cannot execute the profile RPC'
);

select set_config(
  'request.jwt.claims',
  json_build_object(
    'sub', (select inactive_uid from staff_ids),
    'role', 'authenticated'
  )::text,
  true
);

select throws_ok(
  'select public.rpc_staff_me()',
  'P0001', 'not_staff', 'an inactive staff row is refused'
);

select set_config(
  'request.jwt.claims',
  json_build_object(
    'sub', (select team_uid from staff_ids),
    'role', 'authenticated'
  )::text,
  true
);

select throws_ok(
  'select public.rpc_staff_me()',
  'P0001', 'not_staff', 'a team account is refused'
);

select set_config('request.jwt.claims', '{}', true);

select throws_ok(
  'select public.rpc_staff_me()',
  'P0001', 'not_authenticated', 'an anonymous caller is refused'
);

select throws_ok(
  format(
    'insert into public.staff (auth_uid, role, display_name) values (%L, %L, %L)',
    (select team_uid from staff_ids), 'volunteer', 'Unassigned'
  ),
  'P0001', 'staff_station_missing', 'a volunteer must have a station'
);

select * from finish();
rollback;
