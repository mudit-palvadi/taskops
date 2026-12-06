begin;

create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(54);

create temp table mt_ids (
  imposter_uid uuid,
  shield_uid uuid,
  normal_uid uuid,
  admin_uid uuid,
  second_uid uuid,
  third_uid uuid,
  event_id uuid,
  imposter_team uuid,
  shield_team uuid,
  normal_team uuid,
  second_team uuid,
  third_team uuid,
  sabotage_id uuid,
  meltdown_id uuid,
  site1 uuid,
  site2 uuid,
  qr1 text,
  qr2 text,
  other_uid uuid,
  other_event uuid,
  other_team uuid,
  other_sabotage uuid,
  other_meltdown uuid
) on commit drop;

insert into mt_ids default values;

insert into auth.users (
  instance_id, id, aud, role, email, encrypted_password,
  email_confirmed_at, raw_app_meta_data, raw_user_meta_data,
  created_at, updated_at
) values
(
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'mt-imposter@taskops.test',
  extensions.crypt('Imposter-2026', extensions.gen_salt('bf')),
  now(), '{"role":"team"}'::jsonb, '{}'::jsonb, now(), now()
),
(
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'mt-shield@taskops.test',
  extensions.crypt('Shield-2026', extensions.gen_salt('bf')),
  now(), '{"role":"team"}'::jsonb, '{}'::jsonb, now(), now()
),
(
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'mt-normal@taskops.test',
  extensions.crypt('Normal-2026', extensions.gen_salt('bf')),
  now(), '{"role":"team"}'::jsonb, '{}'::jsonb, now(), now()
),
(
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'mt-admin@taskops.test',
  extensions.crypt('Admin-2026', extensions.gen_salt('bf')),
  now(), '{"role":"admin"}'::jsonb, '{}'::jsonb, now(), now()
),
(
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'mt-second@taskops.test',
  extensions.crypt('Second-2026', extensions.gen_salt('bf')),
  now(), '{"role":"team"}'::jsonb, '{}'::jsonb, now(), now()
),
(
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'mt-third@taskops.test',
  extensions.crypt('Third-2026', extensions.gen_salt('bf')),
  now(), '{"role":"team"}'::jsonb, '{}'::jsonb, now(), now()
),
(
  '00000000-0000-0000-0000-000000000000',
  gen_random_uuid(), 'authenticated', 'authenticated',
  'mt-other@taskops.test',
  extensions.crypt('Other-2026', extensions.gen_salt('bf')),
  now(), '{"role":"team"}'::jsonb, '{}'::jsonb, now(), now()
);

update mt_ids
set imposter_uid = (select id from auth.users where email = 'mt-imposter@taskops.test'),
    shield_uid = (select id from auth.users where email = 'mt-shield@taskops.test'),
    normal_uid = (select id from auth.users where email = 'mt-normal@taskops.test'),
    admin_uid = (select id from auth.users where email = 'mt-admin@taskops.test'),
    second_uid = (select id from auth.users where email = 'mt-second@taskops.test'),
    third_uid = (select id from auth.users where email = 'mt-third@taskops.test'),
    other_uid = (select id from auth.users where email = 'mt-other@taskops.test');

insert into public.events (name, phase, starts_at, timezone)
values ('Meltdown Test', 'live', now() - interval '21 minutes', 'UTC')
returning id;

update mt_ids set event_id = (select id from public.events where name = 'Meltdown Test');

insert into public.game_config (event_id, key, value)
select event_id, 'imposter_unlock_minute', '20'::jsonb from mt_ids
union all select event_id, 'zone_block_duration_s', '600'::jsonb from mt_ids
union all select event_id, 'zone_block_max_zones', '3'::jsonb from mt_ids
union all select event_id, 'meltdown_duration_s', '480'::jsonb from mt_ids
union all select event_id, 'meltdown_site_proximity_m', '40'::jsonb from mt_ids
union all select event_id, 'meltdown_site_max_age_s', '90'::jsonb from mt_ids
union all select event_id, 'meltdown_payout_split', '"each"'::jsonb from mt_ids
union all select event_id, 'meltdown_penalty_scope', '"points"'::jsonb from mt_ids
union all select event_id, 'meltdown_sites',
  '[{"label":"North","lat":12.9716,"lng":77.5946},{"label":"South","lat":12.9726,"lng":77.5956}]'::jsonb
  from mt_ids;

insert into public.teams (event_id, name, login_name, login_email, auth_uid, color)
select event_id, 'Imposter', 'imposter', 'mt-imposter@teams.taskops.example', imposter_uid, '#F5A623' from mt_ids
union all
select event_id, 'Shield', 'shield', 'mt-shield@teams.taskops.example', shield_uid, '#3FA9F5' from mt_ids
union all
select event_id, 'Normal', 'normal', 'mt-normal@teams.taskops.example', normal_uid, '#50E3C2' from mt_ids
union all
select event_id, 'Second', 'second', 'mt-second@teams.taskops.example', second_uid, '#E64A19' from mt_ids
union all
select event_id, 'Third', 'third', 'mt-third@teams.taskops.example', third_uid, '#8E44AD' from mt_ids;

update mt_ids
set imposter_team = (select id from public.teams where name = 'Imposter'),
    shield_team = (select id from public.teams where name = 'Shield'),
    normal_team = (select id from public.teams where name = 'Normal'),
    second_team = (select id from public.teams where name = 'Second'),
    third_team = (select id from public.teams where name = 'Third');

insert into public.events (name, phase, starts_at, timezone)
values ('Other Meltdown Test', 'live', now() - interval '21 minutes', 'UTC');

update mt_ids
set other_event = (select id from public.events where name = 'Other Meltdown Test');

insert into public.teams (event_id, name, login_name, login_email, auth_uid, color)
select other_event, 'Other', 'other', 'mt-other@teams.taskops.example', other_uid, '#9B51E0'
from mt_ids;

update mt_ids
set other_team = (select id from public.teams where name = 'Other');

update public.teams set is_imposter = true where id in (select imposter_team from mt_ids);
update public.teams set is_imposter = true where id in (select second_team from mt_ids);
update public.teams set shield_until = now() + interval '10 minutes' where id = (select shield_team from mt_ids);
update public.teams set points_cached = 100 where id = (select normal_team from mt_ids);
update public.teams set points_cached = 200 where id = (select shield_team from mt_ids);
update public.teams set points_cached = 300 where id = (select imposter_team from mt_ids);
update public.teams set points_cached = 100 where id = (select third_team from mt_ids);

insert into public.staff (auth_uid, role, station_id, display_name)
select admin_uid, 'admin'::public.staff_role, null, 'Meltdown Admin' from mt_ids;

insert into public.positions (team_id, geom, accuracy_m, source, updated_at)
select normal_team, extensions.st_point(77.5946, 12.9716)::extensions.geography, 5, 'test', now() from mt_ids
union all
select shield_team, extensions.st_point(77.5956, 12.9726)::extensions.geography, 5, 'test', now() from mt_ids
union all
select third_team, extensions.st_point(77.5956, 12.9726)::extensions.geography, 5, 'test', now() from mt_ids;

-- start gates -----------------------------------------------------------
select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select normal_uid from mt_ids), 'role', 'authenticated')::text,
  true
);

select throws_ok(
  'select public.rpc_use_imposter(''reactor'', ''{}''::uuid[])',
  'P0001', 'not_imposter', 'a normal team cannot start a meltdown'
);

select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select imposter_uid from mt_ids), 'role', 'authenticated')::text,
  true
);

update public.events set starts_at = now() where id = (select event_id from mt_ids);

select throws_ok(
  'select public.rpc_use_imposter(''reactor'', ''{}''::uuid[])',
  'P0001', 'imposter_locked', 'the reactor is locked before the unlock minute'
);

update public.events set starts_at = now() - interval '21 minutes' where id = (select event_id from mt_ids);

update public.events set phase = 'frozen' where id = (select event_id from mt_ids);

select throws_ok(
  'select public.rpc_use_imposter(''reactor'', ''{}''::uuid[])',
  'P0001', 'event_not_live', 'the reactor requires a live event'
);

update public.events set phase = 'live' where id = (select event_id from mt_ids);

delete from public.game_config
where event_id = (select event_id from mt_ids) and key = 'meltdown_sites';

select throws_ok(
  'select public.rpc_use_imposter(''reactor'', ''{}''::uuid[])',
  'P0001', 'meltdown_config', 'missing meltdown config is refused'
);

insert into public.game_config (event_id, key, value)
select event_id, 'meltdown_sites',
  '[{"label":"North","lat":12.9716,"lng":77.5946},{"label":"South","lat":12.9726,"lng":77.5956}]'::jsonb
  from mt_ids;

-- start ---------------------------------------------------------------
create temp table start1 as
select public.rpc_use_imposter('reactor', '{}'::uuid[]) as j;

update mt_ids
set sabotage_id = (select (j ->> 'sabotage_id')::uuid from start1);

select isnt((select j ->> 'sabotage_id' from start1), null, 'the reactor starts a meltdown');
select is((select j ->> 'kind' from start1), 'reactor', 'the sabotage kind is reactor');
select is((
  select count(*)::int from public.meltdown_sites
  where meltdown_id = (select id from public.meltdowns where sabotage_id = (select sabotage_id from mt_ids))
), 2, 'two sites are created');
select is((
  select penalty_pct from public.meltdowns
  where sabotage_id = (select sabotage_id from mt_ids)
), 10, 'the meltdown starts at the 10% step');

select is((select shield_until from public.teams where id = (select shield_team from mt_ids)), null,
  'the reactor spends an active shield');
select ok((
  select shield_used_sabotage_id = (select sabotage_id from mt_ids)
  from public.teams where id = (select shield_team from mt_ids)
), 'the spent shield is recorded against the sabotage');
select ok((
  select spared_team_ids @> array[(select shield_team from mt_ids)]
  from public.meltdowns where sabotage_id = (select sabotage_id from mt_ids)
), 'the shielded team is spared on the meltdown');

select is((select is_imposter from public.teams where id = (select imposter_team from mt_ids)), true,
  'the imposter marker stays while the meltdown is active');

update mt_ids
set meltdown_id = (select id from public.meltdowns where sabotage_id = (select sabotage_id from mt_ids));

update mt_ids
set site1 = (select id from public.meltdown_sites where meltdown_id = (select meltdown_id from mt_ids) and label = 'North'),
    site2 = (select id from public.meltdown_sites where meltdown_id = (select meltdown_id from mt_ids) and label = 'South');

update mt_ids
set qr1 = (select qr_code from public.meltdown_sites where id = (select site1 from mt_ids)),
    qr2 = (select qr_code from public.meltdown_sites where id = (select site2 from mt_ids));

select ok((select qr1 from mt_ids) like 'TO5M|%', 'the site QR uses the TO5M format');

create temp table start2 as
select public.rpc_use_imposter('reactor', '{}'::uuid[]) as j;

select is((select j ->> 'sabotage_id' from start2),
  (select sabotage_id::text from mt_ids), 'a start retry returns the active sabotage');

select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select second_uid from mt_ids), 'role', 'authenticated')::text,
  true
);

select throws_ok(
  'select public.rpc_use_imposter(''reactor'', ''{}''::uuid[])',
  'P0001', 'meltdown_active', 'only one meltdown may be active per event'
);

-- snapshot scoping -----------------------------------------------------
select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select shield_uid from mt_ids), 'role', 'authenticated')::text,
  true
);

create temp table shield_snap as select public.rpc_event_snapshot(0) as j;

select is((select j -> 'meltdown' from shield_snap), 'null'::jsonb,
  'a shielded team does not see the meltdown');
select is((
  select j -> 'team' -> 'shield_used' ->> 'sabotage_id' from shield_snap
), (select sabotage_id::text from mt_ids),
  'the shield team is told the shield absorbed the sabotage');

select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select imposter_uid from mt_ids), 'role', 'authenticated')::text,
  true
);

create temp table imposter_snap as select public.rpc_event_snapshot(0) as j;

select is((select j -> 'meltdown' from imposter_snap), 'null'::jsonb,
  'the imposter does not see the meltdown state');

select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select normal_uid from mt_ids), 'role', 'authenticated')::text,
  true
);

create temp table normal_snap as select public.rpc_event_snapshot(0) as j;

select isnt((select j -> 'meltdown' from normal_snap), 'null'::jsonb,
  'an affected team sees the meltdown');

-- confirm errors -------------------------------------------------------
select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select normal_uid from mt_ids), 'role', 'authenticated')::text,
  true
);

select throws_ok(
  'select public.rpc_confirm_meltdown_fix(''NOPE'')',
  'P0001', 'site_not_found', 'an unknown site QR is refused'
);

select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select imposter_uid from mt_ids), 'role', 'authenticated')::text,
  true
);

select throws_ok(
  format('select public.rpc_confirm_meltdown_fix(%L)', (select qr1 from mt_ids)),
  'P0001', 'imposter_cannot_fix', 'the imposter cannot clear a site'
);

select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select normal_uid from mt_ids), 'role', 'authenticated')::text,
  true
);

update public.positions
set geom = extensions.st_point(78.0, 13.0)::extensions.geography
where team_id = (select normal_team from mt_ids);

select throws_ok(
  format('select public.rpc_confirm_meltdown_fix(%L)', (select qr1 from mt_ids)),
  'P0001', 'site_too_far', 'a distant team cannot clear a site'
);

update public.positions
set geom = extensions.st_point(77.5946, 12.9716)::extensions.geography,
    updated_at = now() - interval '2 minutes'
where team_id = (select normal_team from mt_ids);

select throws_ok(
  format('select public.rpc_confirm_meltdown_fix(%L)', (select qr1 from mt_ids)),
  'P0001', 'site_too_far', 'a stale position cannot clear a site'
);

update public.positions
set updated_at = now()
where team_id = (select normal_team from mt_ids);

create temp table fix1 as
select public.rpc_confirm_meltdown_fix((select qr1 from mt_ids)) as j;

select is((select j ->> 'meltdown_state' from fix1), 'active', 'the first site keeps the meltdown active');
select is((select state from public.meltdown_sites where id = (select site1 from mt_ids)), 'green',
  'the first site is green');

select throws_ok(
  format('select public.rpc_confirm_meltdown_fix(%L)', (select qr2 from mt_ids)),
  'P0001', 'team_already_fixed', 'the same team cannot clear both sites'
);

select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select shield_uid from mt_ids), 'role', 'authenticated')::text,
  true
);

select throws_ok(
  format('select public.rpc_confirm_meltdown_fix(%L)', (select qr2 from mt_ids)),
  'P0001', 'meltdown_shielded', 'a spared team cannot clear a meltdown site'
);

select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select third_uid from mt_ids), 'role', 'authenticated')::text,
  true
);

create temp table fix2 as
select public.rpc_confirm_meltdown_fix((select qr2 from mt_ids)) as j;

select is((select j ->> 'meltdown_state' from fix2), 'resolved', 'the second site resolves the meltdown');
select is((select state from public.meltdowns where id = (select meltdown_id from mt_ids)), 'resolved',
  'the meltdown is resolved');
select is((select state from public.sabotages where id = (select sabotage_id from mt_ids)), 'resolved',
  'the sabotage is resolved');
select is((select is_imposter from public.teams where id = (select imposter_team from mt_ids)), false,
  'the imposter marker clears when the meltdown resolves');
select is((select points_cached from public.teams where id = (select normal_team from mt_ids)), 110,
  'the normal team receives its payout share');
select is((select points_cached from public.teams where id = (select third_team from mt_ids)), 110,
  'the third team receives its payout share');
select is((select points_cached from public.teams where id = (select shield_team from mt_ids)), 200,
  'the spared shield team is outside the payout');
select is((select points_cached from public.teams where id = (select imposter_team from mt_ids)), 300,
  'the imposter is not paid on success');
select is((select count(*)::int from public.score_ledger where reason = 'meltdown_payout'), 2,
  'two payout ledger rows exist');

-- cross-event isolation: leave another event with an active meltdown ---------
insert into public.sabotages (
  event_id, kind, imposter_team_id, target_zone_ids, state, started_at, ends_at
)
select other_event, 'reactor', other_team, '{}'::uuid[], 'active',
  now(), now() + interval '8 minutes'
from mt_ids;

update mt_ids
set other_sabotage = (
  select id from public.sabotages
  where event_id = (select other_event from mt_ids) and state = 'active'
);

insert into public.meltdowns (
  sabotage_id, started_at, expires_at, state, penalty_pct
)
select other_sabotage, now(), now() + interval '8 minutes', 'active', 10
from mt_ids;

update mt_ids
set other_meltdown = (
  select id from public.meltdowns
  where sabotage_id = (select other_sabotage from mt_ids)
);

create temp table snap1 as
select public.rpc_event_snapshot(0) as j;

select is((select j -> 'meltdown' from snap1), 'null'::jsonb,
  'the snapshot does not leak another event meltdown');
select is((select state from public.meltdowns where id = (select other_meltdown from mt_ids)), 'active',
  'the other event meltdown remains active');

select throws_ok(
  format('select public.rpc_confirm_meltdown_fix(%L)', (select qr1 from mt_ids)),
  'P0001', 'meltdown_not_active', 'a resolved meltdown cannot be fixed'
);

-- admin inject, cancel, tick -------------------------------------------
select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select admin_uid from mt_ids), 'role', 'authenticated')::text,
  true
);

create temp table inject as
select public.rpc_admin_inject_sabotage(
  (select second_team from mt_ids), 'reactor', '{}'::uuid[], 'test meltdown'
) as j;

update mt_ids
set sabotage_id = (select (j ->> 'sabotage_id')::uuid from inject),
    meltdown_id = (select id from public.meltdowns where sabotage_id = (select (j ->> 'sabotage_id')::uuid from inject));

select isnt((select j ->> 'sabotage_id' from inject), null, 'the admin injects a meltdown');

create temp table cancel as
select public.rpc_admin_cancel_sabotage((select sabotage_id from mt_ids), 'cancel reactor') as j;

select is((select j ->> 'state' from cancel), 'cancelled', 'the admin cancels the reactor sabotage');
select is((select state from public.meltdowns where id = (select meltdown_id from mt_ids)), 'failed',
  'the cancelled meltdown is failed');
select is((select count(*)::int from public.score_ledger where reason = 'meltdown_penalty'), 0,
  'an admin cancel applies no penalty');
select is((select state from public.sabotages where id = (select sabotage_id from mt_ids)), 'cancelled',
  'the sabotage is cancelled');
select is((select is_imposter from public.teams where id = (select second_team from mt_ids)), false,
  'the admin cancel clears the imposter marker');

select public.rpc_admin_grant_imposter(
  (select second_team from mt_ids), 're-grant after cancel'
);

select set_config(
  'request.jwt.claims',
  json_build_object('sub', (select second_uid from mt_ids), 'role', 'authenticated')::text,
  true
);

create temp table restart as
select public.rpc_use_imposter('reactor', '{}'::uuid[]) as j;

update mt_ids
set sabotage_id = (select (j ->> 'sabotage_id')::uuid from restart),
    meltdown_id = (select id from public.meltdowns where sabotage_id = (select (j ->> 'sabotage_id')::uuid from restart));

select isnt((select j ->> 'sabotage_id' from restart), null, 'the admin can re-grant the power after a cancel');

update public.meltdowns
set started_at = now() - interval '8 minutes',
    expires_at = now() - interval '1 second'
where id = (select meltdown_id from mt_ids);

create temp table tick as
select public.tick_meltdowns() as changed;

select is((select state from public.meltdowns where id = (select meltdown_id from mt_ids)), 'failed',
  'the tick fails the expiry');
select is((select penalty_pct from public.meltdowns where id = (select meltdown_id from mt_ids)), 25,
  'the expiry applies 25%');
select is((select state from public.sabotages where id = (select sabotage_id from mt_ids)), 'failed',
  'the sabotage is failed');
select is((select is_imposter from public.teams where id = (select second_team from mt_ids)), false,
  'the imposter marker clears when the meltdown fails');
select is((
  select count(*)::int from public.score_ledger where reason = 'meltdown_penalty'
), 4, 'the failure penalises every affected team');
select is((
  select sum(delta)::int from public.score_ledger where reason = 'meltdown_bounty'
), 181, 'the causing imposter receives the actual bounty');

select is((select changed from tick), 1, 'the tick reports the meltdown transition');
select is((select count(*)::int from public.audit_log where action like 'system.meltdown%'), 1,
  'the cron failure is audited with a null actor');

select * from finish();
rollback;
