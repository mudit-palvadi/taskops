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
  v_zone record;
  v_station uuid;
  v_n integer := 0;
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

  perform public.generate_zone_grid(
    v_event, 12.9716, 77.5946, 120, 3
  );

  update public.events
  set campus_bbox = (
    select extensions.st_envelope(extensions.st_collect(geom))
    from public.zones
    where event_id = v_event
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

  for v_zone in
    select id, label, center
    from public.zones
    where event_id = v_event
    order by label
    limit 3
  loop
    v_n := v_n + 1;

    insert into public.stations (event_id, name, geom)
    values (v_event, 'Demo Station ' || v_n, v_zone.center)
    returning id into v_station;

    insert into public.tasks (
      event_id, zone_id, station_id, riddle_md,
      base_points, geom, arrival_radius_m
    ) values (
      v_event,
      v_zone.id,
      v_station,
      'Demo riddle ' || v_n || ': find the volunteer at station '
        || v_zone.label || '.',
      100,
      v_zone.center,
      40
    );
  end loop;

  insert into public.task_reveals (team_id, task_id)
  select v_team, id
  from public.tasks
  where event_id = v_event;

  insert into public.staff (auth_uid, role, station_id, display_name)
  values (
    v_vol_uid,
    'volunteer',
    (
      select id
      from public.stations
      where event_id = v_event
      order by name
      limit 1
    ),
    'Demo Volunteer'
  );

  raise notice 'Demo event %, team %, rotating staff passcode enabled', v_event, v_team;
end;
$$;
