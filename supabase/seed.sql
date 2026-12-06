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
    -- Rotating blackouts are paused for the volunteer demo; set this to 2 to
    -- enable the demo rotation again.
    (v_event, 'rotation_zone_count', '0'::jsonb),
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
    ('radar', 'Radar', 30, 1, '{"duration_s": 30}'::jsonb),
    ('hint', 'Riddle Hint', 20, null, '{}'::jsonb)
  on conflict (code) do update set
    name = excluded.name,
    cost = excluded.cost,
    purchase_limit = excluded.purchase_limit,
    config = excluded.config;

  -- Demo hex grid over the VIT Chennai campus bbox. The 80 m cell edge is a
  -- placeholder; labels are Z01, Z02, ... in row order. The two task/station
  -- points below keep their old POI centers and snap to the nearest hex.
  perform public.generate_zone_grid_bbox(
    v_event,
    extensions.st_makeenvelope(
      80.1507363, 12.8385517, 80.1621227, 12.8475158, 4326
    ),
    80
  );

  -- Demo lootboxes: one per hex cell across the campus, with every fifth
  -- zone rare. The 40 m radius and drop weights remain placeholders.
  insert into public.game_config (event_id, key, value)
  select
    v_event,
    'lootbox_spawns',
    (
      select jsonb_agg(
        jsonb_build_object(
          'lat', c.lat,
          'lng', c.lng,
          'tier', case when c.rn % 5 = 0 then 'rare' else 'common' end
        )
        order by c.label
      )
      from (
        select z.label,
          round(extensions.st_y(extensions.st_centroid(z.geom::extensions.geometry))::numeric, 7) as lat,
          round(extensions.st_x(extensions.st_centroid(z.geom::extensions.geometry))::numeric, 7) as lng,
          row_number() over (order by z.label) as rn
        from public.zones z
        where z.event_id = v_event
      ) c
    )
  on conflict (event_id, key) do update set value = excluded.value;

  -- The function skips an existing lootbox within 1 m, so a repeated seed does
  -- not duplicate or reset a claim.
  perform public.spawn_lootboxes(v_event);

  v_tennis_point := extensions.st_setsrid(
    extensions.st_makepoint(80.1531055, 12.8429386),
    4326
  )::extensions.geography;

  v_ab3_point := extensions.st_setsrid(
    extensions.st_makepoint(80.1548591, 12.8438682),
    4326
  )::extensions.geography;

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
    base_points, geom, arrival_radius_m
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
      40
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
