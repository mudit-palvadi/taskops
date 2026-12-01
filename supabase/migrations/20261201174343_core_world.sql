-- 0001 — world, identity, stations, tasks
-- PostGIS lives in the extensions schema; types and functions are qualified.

create extension if not exists postgis with schema extensions;

create type public.event_phase as enum ('lobby', 'live', 'rush', 'paused', 'frozen', 'published');
create type public.staff_role as enum ('admin', 'volunteer');
create type public.session_state as enum ('active', 'paused', 'finished', 'abandoned');
create type public.interval_closed_by as enum ('passcode', 'finish');
create type public.sabotage_kind as enum ('zone_lockout', 'reactor');
create type public.sabotage_state as enum ('active', 'resolved', 'failed', 'cancelled');
create type public.meltdown_state as enum ('active', 'resolved', 'failed');
create type public.site_state as enum ('red', 'green');
create type public.lootbox_status as enum ('dormant', 'available', 'looted');

create table public.events (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  phase public.event_phase not null default 'lobby',
  starts_at timestamptz,
  ends_at timestamptz,
  timezone text not null default 'UTC',
  campus_bbox extensions.geometry(Polygon, 4326),
  event_passcode_hash text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.game_config (
  event_id uuid not null references public.events (id) on delete cascade,
  key text not null,
  value jsonb not null,
  version integer not null default 1,
  updated_at timestamptz not null default now(),
  primary key (event_id, key)
);

create table public.zones (
  id uuid primary key default gen_random_uuid(),
  event_id uuid not null references public.events (id) on delete cascade,
  q integer not null,
  r integer not null,
  label text not null,
  geom extensions.geometry(Polygon, 4326) not null,
  center extensions.geography(Point, 4326) not null,
  neighbors uuid[] not null default '{}'::uuid[],
  ring smallint,
  blackout_until timestamptz,
  created_at timestamptz not null default now(),
  unique (event_id, q, r)
);
create index zones_event_idx on public.zones (event_id);
create index zones_geom_gix on public.zones using gist (geom);
create index zones_center_gix on public.zones using gist (center);

create table public.zone_blackouts (
  id uuid primary key default gen_random_uuid(),
  event_id uuid not null references public.events (id) on delete cascade,
  zone_ids uuid[] not null,
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  reason text not null check (reason in ('rotation', 'sabotage')),
  created_at timestamptz not null default now(),
  check (ends_at > starts_at)
);
create index zone_blackouts_event_time_idx on public.zone_blackouts (event_id, ends_at);

create table public.teams (
  id uuid primary key default gen_random_uuid(),
  event_id uuid not null references public.events (id) on delete cascade,
  name text not null,
  join_code text not null,
  color text not null,
  points_cached integer not null default 0,
  energy_cached integer not null default 0,
  is_imposter boolean not null default false,
  shield_until timestamptz,
  created_at timestamptz not null default now(),
  unique (event_id, join_code),
  unique (event_id, name)
);

create table public.team_devices (
  id uuid primary key default gen_random_uuid(),
  team_id uuid not null references public.teams (id) on delete cascade,
  auth_uid uuid not null references auth.users (id) on delete cascade,
  device_id text not null,
  last_seen timestamptz not null default now(),
  created_at timestamptz not null default now(),
  unique (team_id),
  unique (auth_uid),
  unique (device_id)
);

create table public.staff (
  id uuid primary key default gen_random_uuid(),
  auth_uid uuid not null unique references auth.users (id) on delete cascade,
  role public.staff_role not null,
  station_id uuid,
  display_name text not null,
  active boolean not null default true,
  created_at timestamptz not null default now()
);

create table public.staff_devices (
  staff_id uuid not null references public.staff (id) on delete cascade,
  device_id text not null,
  first_seen timestamptz not null default now(),
  last_seen timestamptz not null default now(),
  primary key (staff_id, device_id)
);

create table public.stations (
  id uuid primary key default gen_random_uuid(),
  event_id uuid not null references public.events (id) on delete cascade,
  name text not null,
  geom extensions.geography(Point, 4326) not null,
  created_at timestamptz not null default now(),
  unique (event_id, name)
);
create index stations_geom_gix on public.stations using gist (geom);

alter table public.staff
  add constraint staff_station_fk
  foreign key (station_id) references public.stations (id) on delete set null;

create table public.tasks (
  id uuid primary key default gen_random_uuid(),
  event_id uuid not null references public.events (id) on delete cascade,
  zone_id uuid not null references public.zones (id) on delete cascade,
  station_id uuid not null references public.stations (id) on delete restrict,
  riddle_md text not null,
  hint_md text,
  base_points integer not null check (base_points > 0),
  geom extensions.geography(Point, 4326) not null,
  arrival_radius_m integer not null,
  gate_id text,
  hidden_until timestamptz,
  max_awards integer not null default 1,
  created_at timestamptz not null default now()
);
create index tasks_event_idx on public.tasks (event_id);
create index tasks_zone_idx on public.tasks (zone_id);
create index tasks_station_idx on public.tasks (station_id);
create index tasks_geom_gix on public.tasks using gist (geom);
