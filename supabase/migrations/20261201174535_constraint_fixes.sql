-- 0005 — constraint fixes after the schema review

alter table public.finish_claims
  add constraint finish_claims_not_both
  check (voided_at is null or redeemed_at is null);

alter table public.checkins
  add constraint checkins_session_unique unique (session_id);

alter table public.riddle_intervals
  add constraint riddle_intervals_closed_pair
  check ((ended_at is null) = (closed_by is null));

alter table public.events
  add constraint events_time_order
  check (starts_at is null or ends_at is null or ends_at > starts_at);

alter table public.tasks drop column max_awards;

-- Rule history: game_config keeps the live value, this keeps every version.
create table public.game_config_history (
  id bigserial primary key,
  event_id uuid not null references public.events (id) on delete cascade,
  key text not null,
  value jsonb not null,
  version integer not null,
  changed_at timestamptz not null default now(),
  changed_by uuid
);
create index game_config_history_event_idx
  on public.game_config_history (event_id, key, changed_at);

alter table public.game_config_history enable row level security;
