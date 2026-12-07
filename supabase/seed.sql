-- Demo event seed. TABLES: this is test data, not the real event.
-- Run by `supabase db reset` locally, and applied to the remote project once.
-- Real campus, grid size, and riddle content are still open; these values are
-- placeholders.

do $$
declare
  v_event uuid;
  v_team uuid;
  v_uid uuid := gen_random_uuid();
  v_vol_uid uuid := gen_random_uuid();
  v_tennis_station uuid;
  v_ab3_station uuid;
  v_tennis_point extensions.geography;
  v_ab3_point extensions.geography;
  v_boundary extensions.geometry;
begin
  delete from public.events where name = 'Campus Demo (placeholders)';
  delete from auth.users
  where email in (
    'demo-team@teams.taskops.example',
    'demo-volunteer@taskops.example'
  );

  insert into public.events (
    name, phase, starts_at, ends_at, timezone
  ) values (
    'Campus Demo (placeholders)',
    'live',
    now(),
    null,
    'Asia/Kolkata'
  )
  returning id into v_event;

  insert into public.game_config (event_id, key, value)
  values
    (v_event, 'staff_passcode_interval_s', '300'::jsonb),
    (v_event, 'staff_passcode_digits', '6'::jsonb),
    (v_event, 'staff_passcode_grace_s', '30'::jsonb),
    (v_event, 'staff_passcode_attempts_per_minute', '10'::jsonb),
    (v_event, 'task_energy_reward', '50'::jsonb),
    (v_event, 'imposter_unlock_minute', '20'::jsonb),
    (v_event, 'zone_block_duration_s', '600'::jsonb),
    (v_event, 'zone_block_max_zones', '3'::jsonb),
    (v_event, 'rotation_interval_s', '1200'::jsonb),
    (v_event, 'rotation_duration_s', '180'::jsonb),
    -- The rotation blocks 4-5 random zones; set this to 0 to pause rotations.
    (v_event, 'rotation_zone_count', '5'::jsonb),
    (v_event, 'meltdown_duration_s', '480'::jsonb),
    (v_event, 'meltdown_site_proximity_m', '40'::jsonb),
    (v_event, 'meltdown_site_max_age_s', '90'::jsonb),
    (v_event, 'meltdown_payout_split', '"each"'::jsonb),
    (v_event, 'meltdown_penalty_scope', '"points"'::jsonb),
    (v_event, 'meltdown_sites',
      '[{"label":"North","lat":12.8438682,"lng":80.1548591},
        {"label":"South","lat":12.8429386,"lng":80.1531055}]'::jsonb),
    -- DEMO PLACEHOLDERS — PRD §8 open. The claim radius and drop weights are
    -- test values, not the final event design. Spawn points are generated from
    -- the hex grid below: one box per zone, every fifth zone rare.
    (v_event, 'lootbox_claim_radius_m', '40'::jsonb),
    (v_event, 'lootbox_drop_tables',
      '{"common":[{"kind":"energy","amount":25,"weight":75},
                  {"kind":"points","amount":10,"weight":20},
                  {"kind":"imposter","amount":1,"weight":5}],
        "rare":[{"kind":"energy","amount":50,"weight":55},
                {"kind":"points","amount":25,"weight":35},
                {"kind":"imposter","amount":1,"weight":10}],
        "default":[{"kind":"energy","amount":25,"weight":100}]}'::jsonb);

  insert into public.items (code, name, cost, purchase_limit, config)
  values
    ('shield', 'Sabotage Shield', 40, 1, '{"duration_s": 600}'::jsonb),
    ('radar', 'Radar', 30, null, '{"duration_s": 30}'::jsonb),
    ('hint', 'Riddle Hint', 20, null, '{}'::jsonb)
  on conflict (code) do update set
    name = excluded.name,
    cost = excluded.cost,
    purchase_limit = excluded.purchase_limit,
    config = excluded.config;

  -- Play-area outline supplied by the event owner (2026-12-08). Every hex cell
  -- that touches it is clipped to it, so no zone extends outside the play area.
  -- The 80 m cell edge is a placeholder; labels are Z01, Z02, ... in row order.
  -- The two task/station points below keep their old POI centers and snap to the
  -- nearest hex.
  v_boundary := extensions.st_geomfromtext(
    'POLYGON((
      80.1528472 12.8404651,
      80.1531318 12.8401634,
      80.1535863 12.8396828,
      80.1537862 12.8394781,
      80.1540570 12.8391395,
      80.1542583 12.8389896,
      80.1543865 12.8388891,
      80.1545330 12.8387032,
      80.1545813 12.8389813,
      80.1546164 12.8391451,
      80.1546457 12.8392842,
      80.1547083 12.8394200,
      80.1549285 12.8393894,
      80.1550326 12.8393443,
      80.1551694 12.8392659,
      80.1553946 12.8392252,
      80.1555095 12.8393798,
      80.1555914 12.8395528,
      80.1554849 12.8398007,
      80.1549517 12.8399765,
      80.1551911 12.8405548,
      80.1553148 12.8408408,
      80.1559344 12.8407112,
      80.1566401 12.8406323,
      80.1566918 12.8407764,
      80.1567543 12.8409377,
      80.1568400 12.8411257,
      80.1569795 12.8412429,
      80.1571470 12.8414082,
      80.1574338 12.8414400,
      80.1575623 12.8416954,
      80.1578044 12.8422121,
      80.1583181 12.8432240,
      80.1580457 12.8433803,
      80.1583185 12.8439847,
      80.1586877 12.8449641,
      80.1593180 12.8449587,
      80.1602628 12.8445311,
      80.1611950 12.8440957,
      80.1614532 12.8448929,
      80.1607733 12.8451418,
      80.1606071 12.8447099,
      80.1603236 12.8448345,
      80.1600277 12.8449769,
      80.1597492 12.8451206,
      80.1590995 12.8454152,
      80.1588123 12.8453240,
      80.1584318 12.8451310,
      80.1582030 12.8441753,
      80.1580333 12.8437863,
      80.1579353 12.8436172,
      80.1576985 12.8437521,
      80.1575771 12.8436039,
      80.1574202 12.8435460,
      80.1572743 12.8434534,
      80.1570333 12.8435638,
      80.1559915 12.8440485,
      80.1545012 12.8447643,
      80.1538429 12.8447376,
      80.1532847 12.8447513,
      80.1530873 12.8449398,
      80.1528541 12.8451693,
      80.1526263 12.8452507,
      80.1524094 12.8450719,
      80.1519627 12.8446922,
      80.1520521 12.8444783,
      80.1521978 12.8441537,
      80.1519168 12.8441284,
      80.1516785 12.8443207,
      80.1515004 12.8443429,
      80.1514064 12.8442252,
      80.1513092 12.8439440,
      80.1513309 12.8436014,
      80.1513474 12.8434452,
      80.1526206 12.8432828,
      80.1526559 12.8423560,
      80.1533334 12.8417630,
      80.1534625 12.8414084,
      80.1533434 12.8411487,
      80.1531000 12.8408728,
      80.1528514 12.8404715,
      80.1528472 12.8404651
    ))',
    4326
  );
  -- The grid frame is the campus bbox, not the play-area envelope, so clipped
  -- cells keep their campus-grid labels (Z11, Z68, ...) instead of being
  -- renumbered from Z01.
  update public.events
  set campus_bbox = extensions.st_makeenvelope(
    80.1507363, 12.8385517, 80.1621227, 12.8475158, 4326
  )
  where id = v_event;

  perform public.generate_zone_grid_polygon(v_event, v_boundary, 80);

  -- Demo lootboxes spawn only in these zones, one box per 2-3 allowed zones,
  -- chosen at random, with every fifth box rare. The 40 m radius and drop
  -- weights remain placeholders.
  delete from public.game_config
  where event_id = v_event and key = 'lootbox_spawns';

  insert into public.game_config (event_id, key, value)
  select
    v_event,
    'lootbox_spawn_ratio',
    '{"min_zones_per_box":2,"max_zones_per_box":3}'::jsonb
  on conflict (event_id, key) do update set value = excluded.value;

  insert into public.game_config (event_id, key, value)
  select
    v_event,
    'lootbox_zone_labels',
    '["Z68","Z56","Z57","Z45","Z58","Z33","Z46","Z21","Z34",
      "Z22","Z11","Z23","Z36","Z35","Z37","Z49","Z60","Z62",
      "Z74","Z75","Z76","Z65","Z59","Z47","Z48"]'::jsonb
  on conflict (event_id, key) do update set value = excluded.value;

  -- A repeated seed leaves existing boxes alone; the slot reset re-spawns them.
  perform public.spawn_lootboxes(v_event);

  v_tennis_point := extensions.st_setsrid(
    extensions.st_makepoint(80.1531055, 12.8429386),
    4326
  )::extensions.geography;

  v_ab3_point := extensions.st_setsrid(
    extensions.st_makepoint(80.1548591, 12.8438682),
    4326
  )::extensions.geography;

  insert into auth.users (
    instance_id, id, aud, role, email, encrypted_password,
    email_confirmed_at, confirmation_token, recovery_token,
    email_change_token_new, email_change,
    raw_app_meta_data, raw_user_meta_data,
    created_at, updated_at
  ) values (
    '00000000-0000-0000-0000-000000000000',
    v_uid,
    'authenticated',
    'authenticated',
    'demo-team@teams.taskops.example',
    extensions.crypt('TaskOpsDemo2026!', extensions.gen_salt('bf')),
    now(),
    '',
    '',
    '',
    '',
    '{"role":"team","provider":"email","providers":["email"]}'::jsonb,
    '{"email_verified":true}'::jsonb,
    now(),
    now()
  );

  insert into auth.identities (
    id, user_id, identity_data, provider, provider_id,
    last_sign_in_at, created_at, updated_at
  ) values (
    gen_random_uuid(),
    v_uid,
    jsonb_build_object(
      'sub', v_uid::text,
      'email', 'demo-team@teams.taskops.example',
      'email_verified', false,
      'phone_verified', false
    ),
    'email',
    v_uid::text,
    now(),
    now(),
    now()
  );

  insert into public.teams (
    event_id, name, login_name, login_email, auth_uid, color
  ) values (
    v_event,
    'Demo Team',
    'demo team',
    'demo-team@teams.taskops.example',
    v_uid,
    '#3FA9F5'
  )
  returning id into v_team;

  insert into public.energy_ledger (team_id, delta, reason)
  values (v_team, 100, 'demo_seed');

  update public.teams
    set energy_cached = 100
  where id = v_team;

  insert into auth.users (
    instance_id, id, aud, role, email, encrypted_password,
    email_confirmed_at, confirmation_token, recovery_token,
    email_change_token_new, email_change,
    raw_app_meta_data, raw_user_meta_data,
    created_at, updated_at
  ) values (
    '00000000-0000-0000-0000-000000000000',
    v_vol_uid,
    'authenticated',
    'authenticated',
    'demo-volunteer@taskops.example',
    extensions.crypt('TaskOpsVol2026!', extensions.gen_salt('bf')),
    now(),
    '',
    '',
    '',
    '',
    '{"role":"volunteer","provider":"email","providers":["email"]}'::jsonb,
    '{"email_verified":true}'::jsonb,
    now(),
    now()
  );

  insert into auth.identities (
    id, user_id, identity_data, provider, provider_id,
    last_sign_in_at, created_at, updated_at
  ) values (
    gen_random_uuid(),
    v_vol_uid,
    jsonb_build_object(
      'sub', v_vol_uid::text,
      'email', 'demo-volunteer@taskops.example',
      'email_verified', false,
      'phone_verified', false
    ),
    'email',
    v_vol_uid::text,
    now(),
    now(),
    now()
  );

  insert into public.stations (event_id, name, geom)
  values (
    v_event,
    'Tennis Court Station',
    v_tennis_point
  )
  returning id into v_tennis_station;

  insert into public.stations (event_id, name, geom)
  values (
    v_event,
    'Academic Block 3 Station',
    v_ab3_point
  )
  returning id into v_ab3_station;

  insert into public.tasks (
    event_id, zone_id, station_id, riddle_md,
    base_points, geom, arrival_radius_m, gate_id
  )
  values
    (
      v_event,
      (
        select z.id
        from public.zones z
        where z.event_id = v_event
        order by z.center <-> v_tennis_point
        limit 1
      ),
      v_tennis_station,
      'Demo riddle 1: find the volunteer at the Tennis Court.',
      100,
      v_tennis_point,
      40,
      null
    ),
    (
      v_event,
      (
        select z.id
        from public.zones z
        where z.event_id = v_event
        order by z.center <-> v_ab3_point
        limit 1
      ),
      v_ab3_station,
      'Demo riddle 2: find the volunteer at Academic Block 3.',
      100,
      v_ab3_point,
      40,
      -- Demo fixture: the visible riddle is gated and the other is ungated so
      -- both flows are visible. Production inserts use the 70% gate default.
      'demo-gate-riddle-2'
    );

  insert into public.task_reveals (team_id, task_id)
  select v_team, id
  from public.tasks
  where event_id = v_event;

  insert into public.staff (auth_uid, role, station_id, display_name)
  values (
    v_vol_uid,
    'volunteer',
    v_tennis_station,
    'Demo Volunteer'
  );

  raise notice 'Demo event %, team %, rotating staff passcode enabled', v_event, v_team;
end;
$$;
