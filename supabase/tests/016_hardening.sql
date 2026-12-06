begin;

create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(14);

create temp table hz_ids (
  admin_uid uuid,
  imposter_uid uuid,
  normal_uid uuid,
  third_uid uuid,
  event_id uuid,
  imposter_team uuid,
  normal_team uuid,
  third_team uuid,
  sabotage_id uuid,
  meltdown_id uuid,
  zone1 uuid,
  zone2 uuid,
  zb1 uuid,
  zb2 uuid
) on commit drop;

insert into hz_ids default values;

insert into auth.users (
  instance_id, id, aud, role, email, encrypted_password,
  email_confirmed_at, raw_app_meta_data, raw_user_meta_data,
  created_at, updated_at
) values
(
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'hz-admin@taskops.test',
  extensions.crypt('Admin-2026', extensions.gen_salt('bf')),
  now(), '{"role":"admin"}'::jsonb, '{}'::jsonb, now(), now()
),
(
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'hz-imposter@taskops.test',
  extensions.crypt('Imposter-2026', extensions.gen_salt('bf')),
  now(), '{"role":"team"}'::jsonb, '{}'::jsonb, now(), now()
),
(
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'hz-normal@taskops.test',
  extensions.crypt('Normal-2026', extensions.gen_salt('bf')),
  now(), '{"role":"team"}'::jsonb, '{}'::jsonb, now(), now()
),
(
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'hz-third@taskops.test',
  extensions.crypt('Third-2026', extensions.gen_salt('bf')),
  now(), '{"role":"team"}'::jsonb, '{}'::jsonb, now(), now()
);

update hz_ids
set admin_uid = (select id from auth.users where email = 'hz-admin@taskops.test'),
    imposter_uid = (select id from auth.users where email = 'hz-imposter@taskops.test'),
    normal_uid = (select id from auth.users where email = 'hz-normal@taskops.test'),
    third_uid = (select id from auth.users where email = 'hz-third@taskops.test');

insert into public.events (name, phase, starts_at, timezone)
values ('Hardening Test', 'live', now() - interval '21 minutes', 'UTC');

update hz_ids set event_id = (select id from public.events where name = 'Hardening Test');

insert into public.game_config (event_id, key, value)
select event_id, 'imposter_unlock_minute', '20'::jsonb from hz_ids
union all select event_id, 'zone_block_duration_s', '600'::jsonb from hz_ids
union all select event_id, 'zone_block_max_zones', '3'::jsonb from hz_ids
union all select event_id, 'meltdown_duration_s', '480'::jsonb from hz_ids
union all select event_id, 'meltdown_site_proximity_m', '40'::jsonb from hz_ids
union all select event_id, 'meltdown_site_max_age_s', '90'::jsonb from hz_ids
union all select event_id, 'meltdown_payout_split', '"each"'::jsonb from hz_ids
union all select event_id, 'meltdown_penalty_scope', '"points"'::jsonb from hz_ids
union all select event_id, 'meltdown_sites',
  '[{"label":"North","lat":12.9716,"lng":77.5946},{"label":"South","lat":12.9726,"lng":77.5956}]'::jsonb
  from hz_ids;

insert into public.teams (event_id, name, login_name, login_email, auth_uid, color)
select event_id, 'Imposter', 'imposter', 'hz-imposter@teams.taskops.example', imposter_uid, '#F5A623' from hz_ids
union all
select event_id, 'Normal', 'normal', 'hz-normal@teams.taskops.example', normal_uid, '#3FA9F5' from hz_ids
union all
select event_id, 'Third', 'third', 'hz-third@teams.taskops.example', third_uid, '#50E3C2' from hz_ids;

update hz_ids
set imposter_team = (select id from public.teams where name = 'Imposter'),
    normal_team = (select id from public.teams where name = 'Normal'),
    third_team = (select id from public.teams where name = 'Third');

update public.teams set is_imposter = true where id = (select imposter_team from hz_ids);

insert into public.staff (auth_uid, role, station_id, display_name)
select admin_uid, 'admin'::public.staff_role, null, 'Hardening Admin' from hz_ids;

select public.generate_zone_grid(event_id, 12.9716, 77.5946, 120, 3) from hz_ids;

update hz_ids
set zone1 = (
  select id from public.zones
  where event_id = (select event_id from hz_ids)
  order by q, r limit 1
),
    zone2 = (
  select id from public.zones
  where event_id = (select event_id from hz_ids)
  order by q, r offset 1 limit 1
);

-- start a meltdown as the imposter -----------------------------------------
select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select imposter_uid from hz_ids), 'role', 'authenticated')::text,
  true
);

create temp table start as
select public.rpc_use_imposter('reactor', '{}'::uuid[]) as j;

update hz_ids
set sabotage_id = (select (j ->> 'sabotage_id')::uuid from start),
    meltdown_id = (
      select id from public.meltdowns
      where sabotage_id = (select (j ->> 'sabotage_id')::uuid from start)
    );

select isnt((select sabotage_id from hz_ids), null, 'the imposter starts a meltdown');

-- PI-29: the trigger blocks a direct second reactor insert ------------------
select throws_ok(
  format(
    $sql$insert into public.sabotages
      (event_id, kind, imposter_team_id, target_zone_ids, state, started_at, ends_at)
      values (%L, 'reactor', %L, '{}'::uuid[], 'active', now(), now() + interval '8 minutes')$sql$,
    (select event_id from hz_ids),
    (select normal_team from hz_ids)
  ),
  'P0001', 'meltdown_active',
  'a direct second reactor insert is refused'
);

-- PI-30: a long configured meltdown is not cut at 480 seconds ---------------
update public.meltdowns
set started_at = now() - interval '9 minutes',
    expires_at = now() + interval '5 minutes'
where id = (select meltdown_id from hz_ids);

create temp table tick_long as
select public.tick_meltdowns() as changed;

select is((select state from public.meltdowns where id = (select meltdown_id from hz_ids)), 'active',
  'a meltdown configured longer than 8 minutes stays active');
select is((select penalty_pct from public.meltdowns where id = (select meltdown_id from hz_ids)), 25,
  'the long meltdown advances to the 25% step');

-- PI-31: admin force-resolve uses the admin action name ----------------------
select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select admin_uid from hz_ids), 'role', 'authenticated')::text,
  true
);

create temp table resolved as
select public.rpc_resolve_meltdown((select meltdown_id from hz_ids), 'resolved') as j;

select is((select state from public.meltdowns where id = (select meltdown_id from hz_ids)), 'resolved',
  'the admin force-resolves the meltdown');
select is((select is_imposter from public.teams where id = (select imposter_team from hz_ids)), false,
  'force-resolve clears the imposter marker');
select is((
  select action from public.audit_log
  where payload ->> 'meltdown_id' = (select meltdown_id::text from hz_ids)
  order by id desc limit 1
), 'admin.meltdown_resolved', 'force-resolve uses the admin action name');

-- PI-33: cancelling one zone block leaves the identical one alone -----------
with ins as (
  insert into public.sabotages
    (event_id, kind, imposter_team_id, target_zone_ids, state, started_at, ends_at)
  select event_id, 'zone_lockout', normal_team, array[zone1, zone2],
    'active', now(), now() + interval '10 minutes'
  from hz_ids
  returning id
)
update hz_ids set zb1 = (select id from ins);

with ins as (
  insert into public.sabotages
    (event_id, kind, imposter_team_id, target_zone_ids, state, started_at, ends_at)
  select event_id, 'zone_lockout', third_team, array[zone1, zone2],
    'active', now() + interval '1 second', now() + interval '10 minutes 1 second'
  from hz_ids
  returning id
)
update hz_ids set zb2 = (select id from ins);

insert into public.zone_blackouts (event_id, zone_ids, starts_at, ends_at, reason)
select event_id, target_zone_ids, started_at, ends_at, 'sabotage'
from public.sabotages
where id in ((select zb1 from hz_ids), (select zb2 from hz_ids));

create temp table cancel as
select public.rpc_admin_cancel_sabotage((select zb1 from hz_ids), 'hardening test') as j;

select is((select state from public.sabotages where id = (select zb1 from hz_ids)), 'cancelled',
  'the admin cancels the first zone block');
select is((
  select count(*)::int from public.zone_blackouts
  where event_id = (select event_id from hz_ids) and reason = 'sabotage'
), 1, 'only the matching zone blackout is removed');
select is((select state from public.sabotages where id = (select zb2 from hz_ids)), 'active',
  'the identical zone block remains active');

-- PI-34: malformed site coordinates are refused on write --------------------
select throws_ok(
  format(
    $sql$update public.game_config
      set value = '[{"label":"North","lat":100,"lng":77.5},{"label":"South","lat":12.9,"lng":77.6}]'::jsonb
      where event_id = %L and key = 'meltdown_sites'$sql$,
    (select event_id from hz_ids)
  ),
  'P0001', 'meltdown_config',
  'an out-of-range latitude is refused'
);

select throws_ok(
  format(
    $sql$update public.game_config
      set value = '[{"label":"North","lat":12.9,"lng":200},{"label":"South","lat":12.9,"lng":77.6}]'::jsonb
      where event_id = %L and key = 'meltdown_sites'$sql$,
    (select event_id from hz_ids)
  ),
  'P0001', 'meltdown_config',
  'an out-of-range longitude is refused'
);

select throws_ok(
  format(
    $sql$update public.game_config
      set value = '[{"label":"North","lat":"oops","lng":77.5},{"label":"South","lat":12.9,"lng":77.6}]'::jsonb
      where event_id = %L and key = 'meltdown_sites'$sql$,
    (select event_id from hz_ids)
  ),
  'P0001', 'meltdown_config',
  'a non-numeric latitude is refused'
);

select lives_ok(
  format(
    $sql$update public.game_config
      set value = '[{"label":"North","lat":12.9716,"lng":77.5946},{"label":"South","lat":12.9726,"lng":77.5956}]'::jsonb
      where event_id = %L and key = 'meltdown_sites'$sql$,
    (select event_id from hz_ids)
  ),
  'valid site coordinates are accepted'
);

select * from finish();
rollback;
