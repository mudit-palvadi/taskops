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
    (v_event, 'meltdown_duration_s', '480'::jsonb),
    (v_event, 'meltdown_site_proximity_m', '40'::jsonb),
    (v_event, 'meltdown_site_max_age_s', '90'::jsonb),
    (v_event, 'meltdown_payout_split', '"each"'::jsonb),
    (v_event, 'meltdown_penalty_scope', '"points"'::jsonb),
    (v_event, 'meltdown_sites',
      '[{"label":"North","lat":12.9716,"lng":77.5946},{"label":"South","lat":12.9726,"lng":77.5956}]'::jsonb);

  insert into public.items (code, name, cost, purchase_limit, config)
  values
    ('shield', 'Sabotage Shield', 40, 1, '{"duration_s": 600}'::jsonb),
    ('radar', 'Radar', 30, 1, '{"duration_s": 30}'::jsonb),
    ('hint', 'Riddle Hint', 20, null, '{}'::jsonb)
  on conflict (code) do update set
    name = excluded.name,
    cost = excluded.cost,
    purchase_limit = excluded.purchase_limit,
    config = excluded.config;

  -- Authored VIT Chennai POI zones. Real footprints + a small approach
  -- buffer are added when the real content is mapped; these are demo shapes.
  with pois(label, q, geom) as (
    values
      ('Tennis Court', 1, extensions.st_geomfromtext('POLYGON((80.1528881 12.8430761,80.1532423 12.8431452,80.1533253 12.8428011,80.1529669 12.8427234,80.1528881 12.8430761))', 4326)),
      ('Academic Block 3', 2, extensions.st_geomfromtext('POLYGON((80.1545230 12.8439464,80.1544273 12.8438016,80.1542745 12.8436088,80.1543547 12.8435454,80.1544332 12.8434839,80.1545656 12.8433911,80.1547004 12.8433199,80.1548292 12.8432412,80.1550103 12.8434970,80.1551863 12.8437884,80.1552975 12.8439348,80.1553613 12.8440927,80.1548759 12.8443842,80.1547983 12.8442607,80.1547017 12.8441638,80.1546157 12.8440738,80.1545230 12.8439464))', 4326)),
      ('Academic Block 1', 3, extensions.st_geomfromtext('POLYGON((80.1530105 12.8440206,80.1530163 12.8440156,80.1530848 12.8439398,80.1530623 12.8438805,80.1530885 12.8438033,80.1529352 12.8436372,80.1529406 12.8435039,80.1530188 12.8434372,80.1530778 12.8433562,80.1531294 12.8433886,80.1533884 12.8432469,80.1537122 12.8433772,80.1540068 12.8430964,80.1540912 12.8431952,80.1538702 12.8434207,80.1539733 12.8435160,80.1538773 12.8436151,80.1539482 12.8436947,80.1539533 12.8438591,80.1535134 12.8442566,80.1533294 12.8440017,80.1532370 12.8441040,80.1531295 12.8441707,80.1530105 12.8440206))', 4326)),
      ('Academic Block 2', 4, extensions.st_geomfromtext('POLYGON((80.1566311 12.8432846,80.1568911 12.8431969,80.1564763 12.8422625,80.1562190 12.8423805,80.1566311 12.8432846))', 4326)),
      ('Academic Block 4', 5, extensions.st_geomfromtext('POLYGON((80.1558405 12.8436348,80.1554997 12.8431741,80.1551701 12.8431336,80.1549998 12.8428031,80.1557708 12.8423335,80.1562978 12.8433939,80.1558405 12.8436348))', 4326)),
      ('Cricket Ground', 6, extensions.st_geomfromtext('POLYGON((80.1545632 12.8424681,80.1547091 12.8424141,80.1548743 12.8423612,80.1551444 12.8422910,80.1554098 12.8422106,80.1556154 12.8421128,80.1556615 12.8419988,80.1555562 12.8418944,80.1554201 12.8417622,80.1551391 12.8417322,80.1548535 12.8417879,80.1546170 12.8418425,80.1544704 12.8419504,80.1543695 12.8421675,80.1543416 12.8423581,80.1544056 12.8425376,80.1545632 12.8424681))', 4326)),
      ('Running Ground', 7, extensions.st_geomfromtext('POLYGON((80.1536529 12.8428438,80.1538525 12.8429073,80.1540144 12.8428596,80.1541518 12.8425473,80.1542193 12.8422495,80.1541545 12.8420672,80.1539579 12.8420064,80.1538410 12.8419963,80.1537231 12.8420602,80.1535286 12.8426654,80.1535504 12.8427859,80.1536529 12.8428438))', 4326)),
      ('Basketball Court', 8, extensions.st_geomfromtext('POLYGON((80.1532035 12.8425712,80.1533717 12.8426073,80.1534576 12.8423344,80.1532824 12.8423002,80.1532035 12.8425712))', 4326)),
      ('Football Court', 9, extensions.st_geomfromtext('POLYGON((80.1536502 12.8426988,80.1538385 12.8421307,80.1541237 12.8422127,80.1539475 12.8427924,80.1536502 12.8426988))', 4326)),
      ('North Square', 10, extensions.st_geomfromtext('POLYGON((80.1543189 12.8441789,80.1541050 12.8439457,80.1538507 12.8441839,80.1540732 12.8443876,80.1543189 12.8441789))', 4326)),
      ('Gazebo', 11, extensions.st_geomfromtext('POLYGON((80.1552141 12.8416100,80.1552195 12.8415311,80.1551008 12.8414102,80.1545884 12.8415259,80.1544535 12.8416573,80.1544643 12.8417415,80.1545722 12.8416258,80.1551116 12.8415153,80.1552141 12.8416100))', 4326)),
      ('Library', 12, extensions.st_geomfromtext('POLYGON((80.1537834 12.8407680,80.1539514 12.8407329,80.1540114 12.8409834,80.1538122 12.8409951,80.1537960 12.8408672,80.1537834 12.8407680))', 4326)),
      ('Administrative Block', 13, extensions.st_geomfromtext('POLYGON((80.1537877 12.8408411,80.1542193 12.8407884,80.1541547 12.8403796,80.1537231 12.8404515,80.1537303 12.8404698,80.1537877 12.8408411))', 4326)),
      ('Swimming Pool', 14, extensions.st_geomfromtext('POLYGON((80.1564173 12.8410752,80.1566543 12.8410290,80.1566002 12.8406922,80.1563564 12.8407649,80.1564173 12.8410752))', 4326)),
      ('Hostel Block D2', 15, extensions.st_geomfromtext('POLYGON((80.1514756 12.8441908,80.1516535 12.8442589,80.1519394 12.8439492,80.1518568 12.8436271,80.1516408 12.8435280,80.1513867 12.8436395,80.1514756 12.8441908))', 4326)),
      ('VIT Pond', 16, extensions.st_geomfromtext('POLYGON((80.1536408 12.8401114,80.1536502 12.8401676,80.1536833 12.8402088,80.1537428 12.8402387,80.1538306 12.8402385,80.1539012 12.8402024,80.1539629 12.8401730,80.1540246 12.8401971,80.1540728 12.8402000,80.1541211 12.8401919,80.1541810 12.8401644,80.1542169 12.8401168,80.1542231 12.8400559,80.1542057 12.8400204,80.1541694 12.8399932,80.1541403 12.8399698,80.1540890 12.8399565,80.1539924 12.8399932,80.1539475 12.8399981,80.1538971 12.8399893,80.1537832 12.8399565,80.1537320 12.8399524,80.1536807 12.8399782,80.1536411 12.8400482,80.1536408 12.8401114))', 4326)),
      ('MG Auditorium', 17, extensions.st_geomfromtext('POLYGON((80.1550239 12.8398726,80.1554298 12.8397651,80.1555237 12.8395396,80.1553550 12.8392941,80.1552165 12.8393251,80.1551368 12.8393877,80.1551489 12.8394317,80.1548598 12.8394954,80.1549016 12.8396415,80.1548563 12.8397407,80.1550239 12.8398726))', 4326))
  )
  insert into public.zones (event_id, q, r, label, geom, center)
  select
    v_event,
    p.q,
    0,
    p.label,
    p.geom,
    extensions.st_pointonsurface(p.geom)::extensions.geography
  from pois p;

  update public.events
  set campus_bbox = extensions.st_makeenvelope(
    80.1507363, 12.8385517, 80.1621227, 12.8475158, 4326
  )
  where id = v_event;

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
    (
      select center
      from public.zones
      where event_id = v_event and label = 'Tennis Court'
    )
  )
  returning id into v_tennis_station;

  insert into public.stations (event_id, name, geom)
  values (
    v_event,
    'Academic Block 3 Station',
    (
      select center
      from public.zones
      where event_id = v_event and label = 'Academic Block 3'
    )
  )
  returning id into v_ab3_station;

  insert into public.tasks (
    event_id, zone_id, station_id, riddle_md,
    base_points, geom, arrival_radius_m
  )
  values
    (
      v_event,
      (
        select id
        from public.zones
        where event_id = v_event and label = 'Tennis Court'
      ),
      v_tennis_station,
      'Demo riddle 1: find the volunteer at the Tennis Court.',
      100,
      (
        select center
        from public.zones
        where event_id = v_event and label = 'Tennis Court'
      ),
      40
    ),
    (
      v_event,
      (
        select id
        from public.zones
        where event_id = v_event and label = 'Academic Block 3'
      ),
      v_ab3_station,
      'Demo riddle 2: find the volunteer at Academic Block 3.',
      100,
      (
        select center
        from public.zones
        where event_id = v_event and label = 'Academic Block 3'
      ),
      40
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
