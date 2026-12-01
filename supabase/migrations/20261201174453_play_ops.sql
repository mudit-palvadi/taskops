-- 0003 — lootboxes, sabotage, radar, positions, operational tables

create table public.lootboxes (
  id uuid primary key default gen_random_uuid(),
  event_id uuid not null references public.events (id) on delete cascade,
  zone_id uuid not null references public.zones (id) on delete cascade,
  geom extensions.geography(Point, 4326) not null,
  tier text not null,
  status public.lootbox_status not null default 'dormant',
  drop_table jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);
create index lootboxes_event_idx on public.lootboxes (event_id);
create index lootboxes_geom_gix on public.lootboxes using gist (geom);

create table public.lootbox_claims (
  lootbox_id uuid primary key references public.lootboxes (id) on delete cascade,
  team_id uuid not null references public.teams (id) on delete cascade,
  claimed_at timestamptz not null default now(),
  reward_kind text not null,
  reward_amount integer not null check (reward_amount >= 0)
);

create table public.sabotages (
  id uuid primary key default gen_random_uuid(),
  event_id uuid not null references public.events (id) on delete cascade,
  kind public.sabotage_kind not null,
  imposter_team_id uuid not null references public.teams (id) on delete cascade,
  target_zone_ids uuid[] not null default '{}'::uuid[],
  state public.sabotage_state not null default 'active',
  started_at timestamptz not null default now(),
  ends_at timestamptz,
  resolved_at timestamptz,
  meta jsonb not null default '{}'::jsonb,
  check (kind <> 'zone_lockout' or cardinality(target_zone_ids) between 1 and 3)
);
create index sabotages_event_idx on public.sabotages (event_id, state);
create unique index sabotages_one_per_imposter
  on public.sabotages (event_id, imposter_team_id) where state <> 'cancelled';

create table public.meltdowns (
  id uuid primary key default gen_random_uuid(),
  sabotage_id uuid not null unique references public.sabotages (id) on delete cascade,
  started_at timestamptz not null default now(),
  expires_at timestamptz not null,
  state public.meltdown_state not null default 'active',
  penalty_pct integer not null default 0,
  check (expires_at > started_at)
);

create table public.meltdown_sites (
  id uuid primary key default gen_random_uuid(),
  meltdown_id uuid not null references public.meltdowns (id) on delete cascade,
  label text not null,
  geom extensions.geography(Point, 4326) not null,
  qr_code text not null unique,
  state public.site_state not null default 'red',
  cleared_by_team_id uuid references public.teams (id) on delete set null,
  cleared_at timestamptz,
  unique (meltdown_id, id)
);
create index meltdown_sites_meltdown_idx on public.meltdown_sites (meltdown_id);

create table public.meltdown_fixes (
  meltdown_id uuid not null references public.meltdowns (id) on delete cascade,
  team_id uuid not null references public.teams (id) on delete cascade,
  site_id uuid not null,
  confirmed_at timestamptz not null default now(),
  unique (meltdown_id, team_id),
  unique (meltdown_id, site_id),
  foreign key (meltdown_id, site_id)
    references public.meltdown_sites (meltdown_id, id) on delete cascade
);

create table public.radar_scans (
  id uuid primary key default gen_random_uuid(),
  team_id uuid not null references public.teams (id) on delete cascade,
  result jsonb not null,
  active boolean not null default true,
  expires_at timestamptz not null,
  created_at timestamptz not null default now(),
  check (expires_at > created_at)
);
create unique index radar_scans_one_active
  on public.radar_scans (team_id) where active;

create table public.positions (
  team_id uuid primary key references public.teams (id) on delete cascade,
  geom extensions.geography(Point, 4326) not null,
  accuracy_m real,
  heading_deg real,
  speed_mps real,
  zone_q integer,
  zone_r integer,
  source text,
  updated_at timestamptz not null default now(),
  seq bigint not null default 0
);
create index positions_updated_idx on public.positions (updated_at);

create table public.broadcast_outbox (
  id bigserial primary key,
  event_id uuid not null references public.events (id) on delete cascade,
  topic text not null,
  payload jsonb not null,
  created_at timestamptz not null default now(),
  sent_at timestamptz
);
create index broadcast_outbox_pending_idx
  on public.broadcast_outbox (event_id, sent_at) where sent_at is null;

create table public.audit_log (
  id bigserial primary key,
  actor_uid uuid,
  action text not null,
  payload jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create table public.push_tokens (
  id uuid primary key default gen_random_uuid(),
  auth_uid uuid not null references auth.users (id) on delete cascade,
  fcm_token text not null unique,
  platform text not null,
  updated_at timestamptz not null default now(),
  unique (auth_uid, platform)
);

create table public.rate_limits (
  key text not null,
  window_start timestamptz not null,
  count integer not null default 1,
  primary key (key, window_start)
);
