# app_staff

Volunteer and admin surfaces. Both are web; there is no Android build.

## Run

```bash
# admin console (includes the Mapbox live map when a public token is supplied)
flutter run -d chrome -t lib/main_admin.dart \
  --dart-define=SUPABASE_URL=https://<project>.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=<publishable key> \
  --dart-define=MAPBOX_ACCESS_TOKEN=pk.<public token>

# volunteer scanner
flutter run -d chrome -t lib/main_volunteer.dart \
  --dart-define=SUPABASE_URL=https://<project>.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=<publishable key>
```

`--dart-define-from-file=../dart_defines.json` supplies all three values from
the ignored local file.

## Build

```bash
flutter build web -t lib/main_admin.dart \
  --dart-define-from-file=../dart_defines.json
flutter build web -t lib/main_volunteer.dart \
  --dart-define-from-file=../dart_defines.json
```

The admin live map uses `mapbox_maps_flutter` on web. Without a public
`MAPBOX_ACCESS_TOKEN` (`pk.`), the screen keeps its lightweight canvas and
shows a token hint instead of failing.

The volunteer and admin routes are role-gated shells. The volunteer claim flow,
passcode display, and admin console sections (teams, volunteers, stations, live
map, sabotage, corrections, audit) are live. The corrections screen adjusts
team points and voids awards; the sabotage screen can print the two meltdown
site QR codes on an A4 sheet.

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
