# Getting an APK

The APK has to be built on a machine with enough memory for Gradle plus the Dart
AOT compiler: about 8 GB free. The 2 GB box this project was written on cannot
do it, so the build is wired for a CI runner instead.

## Option A: GitHub Actions (no local setup)

1. Create an empty **private** repository and push this folder to it
   (`.github/workflows/android.yml` is already there):
   ```bash
   git remote add origin git@github.com:<you>/music-app.git
   git push -u origin main
   ```
2. Base64 the keystore and add it, with its password, as repository secrets:
   ```bash
   base64 -w0 android/keys/music-release.jks     # -> ANDROID_KEYSTORE_BASE64
   grep storePassword android/key.properties      # -> ANDROID_KEYSTORE_PASSWORD
   ```
   Settings -> Secrets and variables -> Actions -> New repository secret.
3. Actions -> "android" -> Run workflow. The APK lands in the run's artifacts.
   Pushing a tag like `v1.0.0` also attaches it to a GitHub Release, which is the
   same channel the in-app updater reads (Settings -> Release channel).

Note: GitHub Actions on this account was blocked by billing in December
(failed payments / spending limit), so check that the account can run workflows
before relying on this route.

## Option B: any machine with 8 GB of RAM

```bash
flutter pub get
flutter build apk --release --split-per-abi
# build/app/outputs/flutter-apk/app-arm64-v8a-release.apk  -> Redmi Note 13 Pro
```

The release build is already signed with `android/keys/music-release.jks`
(passwords in `android/key.properties`, both gitignored). Keep those files: the
same key is what makes every later version install as an update instead of
forcing an uninstall.

## Windows

`flutter build windows` has to run on Windows with Visual Studio (Desktop
development with C++) installed:

```bash
flutter pub get
flutter build windows
# build/windows/x64/runner/Release/  -> zip that folder
```

There is no Windows binary in this handoff; only the source and this command.
