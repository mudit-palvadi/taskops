-- Riddle lists need a short name; the full riddle text stays on the riddle
-- screen. A task is named after its station (the one-to-one admin pairing).
-- The base snapshot body is unchanged; this wrapper adds the name and keeps
-- the reactor-scoping rules from the previous wrapper.

create or replace function public.rpc_event_snapshot(p_seq bigint default 0)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_team public.teams%rowtype;
  v_snapshot jsonb;
  v_tasks jsonb;
  v_spared uuid[];
  v_imposter uuid;
  v_shield jsonb;
begin
  v_snapshot := public.rpc_event_snapshot_base(p_seq);

  select * into v_team from public.teams where auth_uid = v_uid;
  if not found then
    return v_snapshot;
  end if;

  select coalesce(jsonb_agg(
    jsonb_set(
      task.value,
      '{name}',
      to_jsonb(coalesce(station.name, 'Riddle')),
      true
    )
    order by task.ordinality
  ), '[]'::jsonb)
  into v_tasks
  from jsonb_array_elements(coalesce(v_snapshot -> 'tasks', '[]'::jsonb))
    with ordinality as task(value, ordinality)
  left join public.tasks t on t.id = (task.value ->> 'id')::uuid
  left join public.stations station on station.id = t.station_id;

  v_snapshot := jsonb_set(v_snapshot, '{tasks}', v_tasks, true);

  select m.spared_team_ids, s.imposter_team_id
  into v_spared, v_imposter
  from public.meltdowns m
  join public.sabotages s on s.id = m.sabotage_id
  where m.state = 'active'
    and s.event_id = v_team.event_id
  order by m.started_at desc
  limit 1;

  if v_team.id = v_imposter
     or v_team.id = any (coalesce(v_spared, '{}'::uuid[])) then
    v_snapshot := jsonb_set(v_snapshot, '{meltdown}', 'null'::jsonb, true);
  end if;

  select jsonb_build_object(
    'sabotage_id', s.id,
    'used_at', v_team.shield_used_at
  )
  into v_shield
  from public.sabotages s
  join public.meltdowns m on m.sabotage_id = s.id
  where s.id = v_team.shield_used_sabotage_id
    and s.state = 'active'
    and m.state = 'active'
  limit 1;

  v_snapshot := jsonb_set(
    v_snapshot,
    '{team,shield_used}',
    coalesce(v_shield, 'null'::jsonb),
    true
  );

  return v_snapshot;
end;
$$;

revoke all on function public.rpc_event_snapshot(bigint) from public;
revoke all on function public.rpc_event_snapshot(bigint) from anon;
grant execute on function public.rpc_event_snapshot(bigint) to authenticated;
