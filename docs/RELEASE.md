# Android release and Play Store

The player app ships as an Android App Bundle (`.aab`) with the application id
`app.xynix.taskops`. The pubspec version is **0.0.1-alpha+1**; release tags override the build
name/number. The **0.0.1-alpha** bundle was uploaded manually; `v0.0.2-alpha` and later are built and
uploaded by Codemagic when the tag is pushed.

## One-time setup

### 1. Upload key

The release build is signed with an upload key. The local files are:

- `app_player/android/app/upload-keystore.jks`
- `app_player/android/key.properties` (passwords and alias)

Both are ignored by Git. Back them up somewhere safe (password manager or encrypted drive) before
the first upload. If the upload key is lost, reset it in Play Console under **App integrity →
App signing → Upload key reset**; Google holds the actual app-signing key.

### 2. Play Console app

1. Create the app in [Play Console](https://play.google.com/console) with the package name
   `app.xynix.taskops`. The one-time Play Console registration fee applies; the app itself is free.
2. Complete **App content**: privacy policy, ads, content rating, target audience, data safety.
   - Privacy policy: `https://sites.google.com/view/taskops-privacy-policy`
   - Data safety: the app collects precise location and an account identifier for gameplay. It
     does not sell data. Position is sent only while the app is in use.
   - App access: give reviewers a test team name and password; the app has no self-signup.
3. Add the store listing assets: 512 × 512 icon (`app_player/assets/icon/play_store_icon_512.png`),
   1024 × 500 feature graphic, at least two phone screenshots, short and full descriptions.
4. Create the first release under **Testing → Internal testing**, upload
   `app_player/build/app/outputs/bundle/release/app-release.aab`, add testers, and roll out.
   This first upload enrolls the app in Play App Signing.

### 3. Codemagic

This pipeline is only for `app_player`. The staff apps and the backend are not part of it.
Codemagic discovers `codemagic.yaml` at the repository root; the workflow sets
`working_directory: app_player`, so every script and artifact path is relative to the player app.

1. Add the GitHub repository as an app in Codemagic and select the `codemagic.yaml` workflow.
2. **Team settings → Code signing identities → Android keystores**: upload
   `upload-keystore.jks` with the reference name `taskops_upload`. Enter the alias and passwords
   from `key.properties`.
3. Create the environment variable group `supabase`:
   - `SUPABASE_URL` — `https://dsgusfotdnfompcnbboj.supabase.co`
   - `SUPABASE_PUBLISHABLE_KEY` — the project's publishable key (`sb_publishable_...`); keep it out of the repo
4. Create the environment variable group `mapbox`:
   - `MAPBOX_ACCESS_TOKEN` — the public Mapbox token used by the map (secret; never commit it)
5. Create the Google Play service account:
   - In Google Cloud, enable **Google Play Android Developer API** and create a service account.
   - Download its JSON key.
   - In Play Console **Users and permissions**, invite the service account with release
     permissions for this app.
   - In Codemagic, create the group `google_play` with
     `GCLOUD_SERVICE_ACCOUNT_CREDENTIALS` set to the JSON contents (secret).
5. The app must already exist in Play Console (step 2) before the first API upload.

The Codemagic free tier includes 500 build minutes per month. A release run (format, analyze,
test, bundle) takes roughly 6–10 minutes on the included M2 machine.

## GitHub Actions dev builds

The `player` workflow uploads `taskops-player-debug-apk` and the `staff` workflow uploads
`taskops-staff-web` (admin and volunteer web builds). Add repository secrets `SUPABASE_URL`,
`SUPABASE_PUBLISHABLE_KEY`, and `MAPBOX_ACCESS_TOKEN`; without them the artifacts show the
missing-config or map placeholder, but still build.

## Release flow

```sh
git tag v0.0.2-alpha
git push origin v0.0.2-alpha
```

Pushing a `v*` tag triggers the `play-release` workflow. It:

1. derives the version name from the tag (`v0.0.2-alpha` → `0.0.2-alpha`);
2. uses `1000 + Codemagic build number` as the version code, so it never collides with the
   manual first upload (version code 1);
3. writes `key.properties` from the Codemagic keystore;
4. runs format, analyze, and all Flutter tests;
5. builds a signed AAB with the Supabase and Mapbox defines;
6. uploads it to the **closed testing** track (`alpha`).

Promote the build to open testing or production in Play Console when ready. The first manual
upload (step 2) may go to internal testing to enroll the app in Play App Signing; later tag builds
publish to closed testing. Change `--track alpha` in the publishing script to target a custom
closed track.

### Manual and branch builds

Starting `play-release` manually, or from a branch, is safe and does not release anything. The
workflow runs `flutter pub get`, formatting, analysis, and tests, then skips the signing setup, the
release AAB, and the Play upload. The build stays green. Only a `v*` tag builds and uploads a
release.

The Play upload is a Codemagic publishing script guarded by `CM_TAG` (and by the AAB check),
because Codemagic's `publishing` block cannot be conditional. Keep those guards if you edit the
publishing step.

### Tag trigger troubleshooting

If a tag push does not start a build, open the Codemagic app → **Settings → Webhooks** and click
**Update webhook**; the page should show “Webhook is present in repository”. GitHub deliveries for
the `create` and `push` events should return 202. The webhook was missing before `v0.0.5-alpha`;
recreating it restored automatic tag builds.

## Local release build

The first bundle was built locally with:

```sh
cd app_player
flutter build appbundle --release \
  --build-name=0.0.1-alpha \
  --build-number=1 \
  --dart-define=SUPABASE_URL=https://dsgusfotdnfompcnbboj.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=<publishable-key> \
  --dart-define=MAPBOX_ACCESS_TOKEN=<public-mapbox-token>
```

Output: `app_player/build/app/outputs/bundle/release/app-release.aab`.

A release build without `android/key.properties` fails on purpose; the debug signing key is never
used for release.

## App icon

- Source: `app_player/assets/icon/app_icon.png` (1024 × 1024).
- Play listing icon: `app_player/assets/icon/play_store_icon_512.png` (512 × 512).
- Android mipmaps: `mipmap-*/ic_launcher.png` plus the adaptive icon
  (`mipmap-anydpi-v26/ic_launcher.xml` and `ic_launcher_foreground.png` in each density, background
  `#090528`).

## Notes

- Target SDK is 36 (Flutter 3.47.8), which satisfies the current Play requirement.
- The main manifest declares `INTERNET` and the foreground location permissions. Release builds
  need all three at runtime.
- `android/key.properties` and `*.jks` must never be committed.
