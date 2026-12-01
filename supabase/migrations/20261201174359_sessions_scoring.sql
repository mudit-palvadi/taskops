-- 0002 — riddle sessions, claims, check-ins, ledgers, economy

create table public.riddle_sessions (
  id uuid primary key default gen_random_uuid(),
  event_id uuid not null references public.events (id) on delete cascade,
  team_id uuid not null references public.teams (id) on delete cascade,
  task_id uuid not null references public.tasks (id) on delete cascade,
  state public.session_state not null default 'active',
  entered_at timestamptz not null default now(),
  finished_at timestamptz
);
create unique index riddle_sessions_one_active
  on public.riddle_sessions (team_id) where state = 'active';
create index riddle_sessions_team_idx on public.riddle_sessions (team_id, state);

create table public.riddle_intervals (
  id uuid primary key default gen_random_uuid(),
  session_id uuid not null references public.riddle_sessions (id) on delete cascade,
  started_at timestamptz not null default now(),
  ended_at timestamptz,
  closed_by public.interval_closed_by,
  check (ended_at is null or ended_at >= started_at)
);
create index riddle_intervals_session_idx on public.riddle_intervals (session_id);
create unique index riddle_intervals_one_open
  on public.riddle_intervals (session_id) where ended_at is null;

create table public.finish_claims (
  id uuid primary key default gen_random_uuid(),
  code text not null unique,
  session_id uuid not null references public.riddle_sessions (id) on delete cascade,
  team_id uuid not null references public.teams (id) on delete cascade,
  task_id uuid not null references public.tasks (id) on delete cascade,
  created_at timestamptz not null default now(),
  voided_at timestamptz,
  redeemed_at timestamptz,
  redeemed_by uuid references public.staff (id) on delete set null
);
create unique index finish_claims_one_live
  on public.finish_claims (session_id) where voided_at is null and redeemed_at is null;
create index finish_claims_team_idx on public.finish_claims (team_id);

create table public.checkins (
  id uuid primary key default gen_random_uuid(),
  event_id uuid not null references public.events (id) on delete cascade,
  team_id uuid not null references public.teams (id) on delete cascade,
  task_id uuid not null references public.tasks (id) on delete cascade,
  station_id uuid not null references public.stations (id) on delete restrict,
  session_id uuid not null references public.riddle_sessions (id) on delete restrict,
  elapsed_seconds integer not null check (elapsed_seconds >= 0),
  quality text,
  volunteer_points integer not null default 0,
  base_awarded integer not null,
  time_mult numeric(5, 4) not null,
  rush_mult numeric(5, 4) not null default 1,
  created_at timestamptz not null default now(),
  unique (team_id, task_id)
);
create index checkins_event_idx on public.checkins (event_id);

create table public.task_reveals (
  team_id uuid not null references public.teams (id) on delete cascade,
  task_id uuid not null references public.tasks (id) on delete cascade,
  revealed_at timestamptz not null default now(),
  gate_passed_at timestamptz,
  source text,
  primary key (team_id, task_id)
);

create table public.score_ledger (
  id bigserial primary key,
  team_id uuid not null references public.teams (id) on delete cascade,
  delta integer not null,
  reason text not null,
  ref_table text,
  ref_id uuid,
  created_at timestamptz not null default now()
);
create index score_ledger_team_idx on public.score_ledger (team_id, created_at);

create table public.energy_ledger (
  id bigserial primary key,
  team_id uuid not null references public.teams (id) on delete cascade,
  delta integer not null,
  reason text not null,
  ref_table text,
  ref_id uuid,
  created_at timestamptz not null default now()
);
create index energy_ledger_team_idx on public.energy_ledger (team_id, created_at);

create table public.items (
  code text primary key,
  name text not null,
  cost integer,
  purchase_limit integer,
  config jsonb not null default '{}'::jsonb
);

create table public.team_items (
  team_id uuid not null references public.teams (id) on delete cascade,
  item_code text not null references public.items (code) on delete restrict,
  qty integer not null default 0 check (qty >= 0),
  used_at timestamptz,
  primary key (team_id, item_code)
);

create table public.shop_purchases (
  id uuid primary key default gen_random_uuid(),
  team_id uuid not null references public.teams (id) on delete cascade,
  item_code text not null references public.items (code) on delete restrict,
  cost integer not null,
  idempotency_key text not null unique,
  created_at timestamptz not null default now()
);
create index shop_purchases_team_idx on public.shop_purchases (team_id);
