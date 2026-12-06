-- 0038 - backfill zone visits from the latest reported position.
-- The POI-to-hex demo migration left some stored positions with null zone_q/r;
-- resolve those against the current zone geometry so the starting zone is clear.
insert into public.zone_visits (team_id, zone_id, first_visited_at)
select p.team_id, z.id, p.updated_at
from public.positions p
join public.teams t on t.id = p.team_id
join public.zones z
  on z.event_id = t.event_id
 and extensions.st_contains(z.geom, p.geom::extensions.geometry)
on conflict (team_id, zone_id) do nothing;
