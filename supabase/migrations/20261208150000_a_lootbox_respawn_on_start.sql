-- 0055 — respawn lootboxes when an event starts
-- Moving an event from lobby to live replaces the previous random lootbox set
-- with a fresh one. `lootbox_zone_labels` remains the way to bias the spawn to
-- a part of the map (for CAMPUS REAL: the 18 hexes within 300 m of the campus
-- center). Fixed `lootbox_spawns` events keep their boxes, and events with no
-- random config stay startable.

create or replace function public.respawn_lootboxes_on_start()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if exists (
    select 1
    from public.game_config
    where event_id = new.id
      and key = 'lootbox_spawn_ratio'
  ) then
    delete from public.lootboxes where event_id = new.id;
    perform public.spawn_lootboxes(new.id);
  end if;

  return new;
end;
$$;

revoke all on function public.respawn_lootboxes_on_start()
  from public, anon, authenticated;

drop trigger if exists events_respawn_lootboxes_on_start on public.events;

create trigger events_respawn_lootboxes_on_start
after update of phase on public.events
for each row
when (old.phase = 'lobby' and new.phase = 'live')
execute function public.respawn_lootboxes_on_start();
