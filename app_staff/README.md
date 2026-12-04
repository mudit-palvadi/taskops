# app_staff

Volunteer and admin surfaces. Both are web; there is no Android build.

## Run

```bash
# admin console
flutter run -d chrome -t lib/main_admin.dart \
  --dart-define=SUPABASE_URL=https://<project>.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=<publishable key>

# volunteer scanner
flutter run -d chrome -t lib/main_volunteer.dart \
  --dart-define=SUPABASE_URL=https://<project>.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=<publishable key>
```

## Build

```bash
flutter build web -t lib/main_admin.dart
flutter build web -t lib/main_volunteer.dart
```

The volunteer and admin routes are role-gated shells. The volunteer claim flow,
passcode display, and admin sections are placeholders until 1B.4–1B.7.

Both entrypoints use the same auth gate. The active staff row's role (seeded in
`app_metadata.role`) selects `/admin` or `/volunteer`; the router keeps each role
on its own surface. After auth the app loads the active staff row and station
through `rpc_staff_me`; an inactive row signs out.

The database must include `supabase/migrations/20261203091000_b_staff_profile.sql`
(`rpc_staff_me`) and `supabase/migrations/20261203090000_a_staff_station_required.sql`
(the volunteer station invariant). Without the profile migration, sign-in fails with “Could not
load your staff profile.”

## Check

```bash
flutter analyze
flutter test
```
