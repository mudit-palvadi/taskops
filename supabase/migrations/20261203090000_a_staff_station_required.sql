-- 0019 — volunteer station invariant (A-owned table, authored by B for review)
-- Every volunteer must belong to a station. Without this, a NULL station makes
-- the `task.station_id <> staff.station_id` guards evaluate to NULL and fail
-- open, letting an unassigned volunteer look up or redeem any claim.

alter table public.staff
  add constraint staff_volunteer_station_required
  check (role <> 'volunteer' or station_id is not null);
