# app_player

The participant app. Android only, application id `app.xynix.taskops`.

## Run

```bash
flutter run \
  --dart-define=SUPABASE_URL=https://<project>.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=<publishable key>
```

Use the project's publishable key, not the `service_role` key. The app shows a
configuration message when either define is missing.

## Check

```bash
flutter analyze
flutter test
```
