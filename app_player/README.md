# app_player

The participant app. Android only, application id `app.xynix.taskops`.

## Run

```bash
flutter run \
  --dart-define=SUPABASE_URL=https://<project>.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=<publishable key> \
  --dart-define=MAPBOX_ACCESS_TOKEN=<public mapbox token>
```

Use the project's publishable key, not the secret (`service_role`) key. The app shows a
configuration message when either Supabase define is missing. Without the Mapbox
token the map route shows a placeholder; the rest of the app still runs.

## Check

```bash
flutter analyze
flutter test
```
