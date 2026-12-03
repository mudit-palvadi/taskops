-- 0028 - post-event archive and truncation
-- The archive is an admin-only JSON snapshot of the event, its standings, the
-- ledgers, and the play tables. After it is stored, the play rows for that
-- event are deleted; the event, teams, tasks, zones, stations, staff, config,
-- and audit log stay in place.

create table public.event_archives (
  id uuid primary key default gen_random_uuid(),
  event_id uuid not null unique references public.events (id) on delete cascade,
  created_at timestamptz not null default now(),
  created_by uuid references auth.users (id) on delete set null,
  payload jsonb not null
);

alter table public.event_archives enable row level security;
revoke all on public.event_archives from public;

create or replace function public.build_event_archive(p_event_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_payload jsonb;
begin
  select jsonb_build_object(
    'archived_at', pg_catalog.now(),
    'event', jsonb_build_object(
      'id', e.id,
      'name', e.name,
      'phase', e.phase,
      'starts_at', e.starts_at,
      'ends_at', e.ends_at,
      'timezone', e.timezone,
      'campus_bbox', case
        when e.campus_bbox is null then null
        else extensions.st_asgeojson(e.campus_bbox)
      end,
      'created_at', e.created_at
    ),
    'teams', coalesce((
      select jsonb_agg(
        jsonb_build_object(
          'id', t.id,
          'name', t.name,
          'color', t.color,
          'points', t.points_cached,
          'energy', t.energy_cached,
          'is_imposter', t.is_imposter,
          'shield_until', t.shield_until,
          'created_at', t.created_at
        ) order by t.name
      )
      from public.teams t
      where t.event_id = e.id
    ), '[]'::jsonb),
    'standings', coalesce((
      select jsonb_agg(s.obj order by s.rank)
      from (
        select
          row_number() over (order by t.points_cached desc, t.name) as rank,
          jsonb_build_object(
            'rank', row_number() over (order by t.points_cached desc, t.name),
            'team_id', t.id,
            'name', t.name,
            'points', t.points_cached,
            'energy', t.energy_cached
          ) as obj
        from public.teams t
        where t.event_id = e.id
      ) s
    ), '[]'::jsonb),
    'game_config', coalesce((
      select jsonb_agg(to_jsonb(c) order by c.key)
      from public.game_config c
      where c.event_id = e.id
    ), '[]'::jsonb),
    'score_ledger', coalesce((
      select jsonb_agg(to_jsonb(l) order by l.created_at, l.id)
      from public.score_ledger l
      join public.teams t on t.id = l.team_id
      where t.event_id = e.id
    ), '[]'::jsonb),
    'energy_ledger', coalesce((
      select jsonb_agg(to_jsonb(l) order by l.created_at, l.id)
      from public.energy_ledger l
      join public.teams t on t.id = l.team_id
      where t.event_id = e.id
    ), '[]'::jsonb),
    'riddle_sessions', coalesce((
      select jsonb_agg(to_jsonb(s) order by s.entered_at, s.id)
      from public.riddle_sessions s
      where s.event_id = e.id
    ), '[]'::jsonb),
    'riddle_intervals', coalesce((
      select jsonb_agg(to_jsonb(i) order by i.started_at, i.id)
      from public.riddle_intervals i
      join public.riddle_sessions s on s.id = i.session_id
      where s.event_id = e.id
    ), '[]'::jsonb),
    'checkins', coalesce((
      select jsonb_agg(to_jsonb(c) order by c.created_at, c.id)
      from public.checkins c
      where c.event_id = e.id
    ), '[]'::jsonb),
    'finish_claims', coalesce((
      select jsonb_agg(to_jsonb(f) order by f.created_at, f.id)
      from public.finish_claims f
      join public.teams t on t.id = f.team_id
      where t.event_id = e.id
    ), '[]'::jsonb),
    'task_reveals', coalesce((
      select jsonb_agg(to_jsonb(r) order by r.revealed_at, r.team_id, r.task_id)
      from public.task_reveals r
      join public.teams t on t.id = r.team_id
      where t.event_id = e.id
    ), '[]'::jsonb),
    'shop_purchases', coalesce((
      select jsonb_agg(to_jsonb(p) order by p.created_at, p.id)
      from public.shop_purchases p
      join public.teams t on t.id = p.team_id
      where t.event_id = e.id
    ), '[]'::jsonb),
    'item_uses', coalesce((
      select jsonb_agg(to_jsonb(u) order by u.created_at, u.id)
      from public.item_uses u
      join public.teams t on t.id = u.team_id
      where t.event_id = e.id
    ), '[]'::jsonb),
    'team_items', coalesce((
      select jsonb_agg(to_jsonb(i) order by i.team_id, i.item_code)
      from public.team_items i
      join public.teams t on t.id = i.team_id
      where t.event_id = e.id
    ), '[]'::jsonb),
    'lootboxes', coalesce((
      select jsonb_agg(
        jsonb_build_object(
          'id', l.id,
          'event_id', l.event_id,
          'zone_id', l.zone_id,
          'geom', extensions.st_asgeojson(l.geom),
          'tier', l.tier,
          'status', l.status,
          'drop_table', l.drop_table,
          'created_at', l.created_at
        ) order by l.created_at, l.id
      )
      from public.lootboxes l
      where l.event_id = e.id
    ), '[]'::jsonb),
    'lootbox_claims', coalesce((
      select jsonb_agg(to_jsonb(c) order by c.claimed_at)
      from public.lootbox_claims c
      join public.lootboxes l on l.id = c.lootbox_id
      where l.event_id = e.id
    ), '[]'::jsonb),
    'radar_scans', coalesce((
      select jsonb_agg(to_jsonb(r) order by r.created_at, r.id)
      from public.radar_scans r
      join public.teams t on t.id = r.team_id
      where t.event_id = e.id
    ), '[]'::jsonb),
    'sabotages', coalesce((
      select jsonb_agg(to_jsonb(s) order by s.started_at, s.id)
      from public.sabotages s
      where s.event_id = e.id
    ), '[]'::jsonb),
    'meltdowns', coalesce((
      select jsonb_agg(to_jsonb(m) order by m.started_at, m.id)
      from public.meltdowns m
      join public.sabotages s on s.id = m.sabotage_id
      where s.event_id = e.id
    ), '[]'::jsonb),
    'meltdown_sites', coalesce((
      select jsonb_agg(
        jsonb_build_object(
          'id', ms.id,
          'meltdown_id', ms.meltdown_id,
          'label', ms.label,
          'geom', extensions.st_asgeojson(ms.geom),
          'qr_code', ms.qr_code,
          'state', ms.state,
          'cleared_by_team_id', ms.cleared_by_team_id,
          'cleared_at', ms.cleared_at
        ) order by ms.label, ms.id
      )
      from public.meltdown_sites ms
      join public.meltdowns m on m.id = ms.meltdown_id
      join public.sabotages s on s.id = m.sabotage_id
      where s.event_id = e.id
    ), '[]'::jsonb),
    'meltdown_fixes', coalesce((
      select jsonb_agg(to_jsonb(f) order by f.confirmed_at, f.meltdown_id, f.team_id)
      from public.meltdown_fixes f
      join public.meltdowns m on m.id = f.meltdown_id
      join public.sabotages s on s.id = m.sabotage_id
      where s.event_id = e.id
    ), '[]'::jsonb),
    'zone_blackouts', coalesce((
      select jsonb_agg(to_jsonb(b) order by b.starts_at, b.id)
      from public.zone_blackouts b
      where b.event_id = e.id
    ), '[]'::jsonb)
  )
  into v_payload
  from public.events e
  where e.id = p_event_id;

  if v_payload is null then
    raise exception 'event_not_found' using errcode = 'P0001';
  end if;

  return v_payload;
end;
$$;

revoke all on function public.build_event_archive(uuid) from public;

create or replace function public.rpc_admin_archive_event(
  p_event_id uuid,
  p_confirm text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid;
  v_event public.events%rowtype;
  v_archive public.event_archives%rowtype;
  v_payload jsonb;
  v_teams uuid[];
begin
  v_uid := public.assert_admin();

  select * into v_event
  from public.events
  where id = p_event_id
  for update;

  if not found then
    raise exception 'event_not_found' using errcode = 'P0001';
  end if;

  if p_confirm is null or btrim(p_confirm) <> v_event.name then
    raise exception 'confirm_mismatch' using errcode = 'P0001';
  end if;

  if v_event.phase not in ('frozen', 'published') then
    raise exception 'event_not_finished' using errcode = 'P0001';
  end if;

  select * into v_archive
  from public.event_archives
  where event_id = p_event_id;

  if found then
    return jsonb_build_object(
      'archive_id', v_archive.id,
      'event_id', p_event_id,
      'already_archived', true
    );
  end if;

  v_payload := public.build_event_archive(p_event_id);

  insert into public.event_archives (event_id, created_by, payload)
  values (p_event_id, v_uid, v_payload)
  returning * into v_archive;

  select coalesce(array_agg(id), '{}'::uuid[])
  into v_teams
  from public.teams
  where event_id = p_event_id;

  delete from public.finish_claims where team_id = any (v_teams);
  delete from public.checkins where event_id = p_event_id;
  delete from public.riddle_intervals
  where session_id in (
    select id from public.riddle_sessions where event_id = p_event_id
  );
  delete from public.riddle_sessions where event_id = p_event_id;
  delete from public.shop_purchases where team_id = any (v_teams);
  delete from public.item_uses where team_id = any (v_teams);
  delete from public.team_items where team_id = any (v_teams);
  delete from public.lootbox_claims
  where lootbox_id in (
    select id from public.lootboxes where event_id = p_event_id
  );
  delete from public.lootboxes where event_id = p_event_id;
  delete from public.radar_scans where team_id = any (v_teams);
  delete from public.positions where team_id = any (v_teams);
  delete from public.task_reveals where team_id = any (v_teams);
  delete from public.meltdowns
  where sabotage_id in (
    select id from public.sabotages where event_id = p_event_id
  );
  delete from public.sabotages where event_id = p_event_id;
  delete from public.zone_blackouts where event_id = p_event_id;
  delete from public.broadcast_outbox where event_id = p_event_id;
  delete from public.score_ledger where team_id = any (v_teams);
  delete from public.energy_ledger where team_id = any (v_teams);

  return jsonb_build_object(
    'archive_id', v_archive.id,
    'event_id', p_event_id,
    'already_archived', false,
    'payload_bytes', octet_length(v_payload::text)
  );
end;
$$;

revoke all on function public.rpc_admin_archive_event(uuid, text) from public;
grant execute on function public.rpc_admin_archive_event(uuid, text) to authenticated;

create or replace function public.rpc_admin_event_archive(p_event_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_payload jsonb;
begin
  perform public.assert_admin();

  select payload into v_payload
  from public.event_archives
  where event_id = p_event_id;

  if not found then
    raise exception 'archive_not_found' using errcode = 'P0001';
  end if;

  return v_payload;
end;
$$;

revoke all on function public.rpc_admin_event_archive(uuid) from public;
grant execute on function public.rpc_admin_event_archive(uuid) to authenticated;
