# app_staff

Volunteer and admin surfaces. Both are web; there is no Android build.

## Run

```bash
# admin console
flutter run -d chrome -t lib/main_admin.dart \
  --dart-define=SUPABASE_URL=https://<project>.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=<publishable key>

# volunteer scanner
flutter run -d chrome -t lib/main_volunteer.dart \
  --dart-define=SUPABASE_URL=https://<project>.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=<publishable key>
```

## Build

```bash
flutter build web -t lib/main_admin.dart
flutter build web -t lib/main_volunteer.dart
```

The volunteer surface accepts a typed claim code when the browser camera is not
available.

Both entrypoints use the same auth gate. The signed-in user's
`app_metadata.role` selects `/admin` or `/volunteer`; the router keeps each role
on its own surface.

## Check

```bash
flutter analyze
flutter test
```
