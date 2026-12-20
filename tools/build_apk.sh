#!/usr/bin/env bash
# Builds the signed release APK and prints its path.
# Needs: Flutter on PATH, JDK 17, Android SDK with platform 37 and build-tools 37.
# On a small machine set JAVA_HOME/ANDROID_HOME first; gradle.properties is tuned
# for a 2 GB box, raise org.gradle.jvmargs on a bigger one for a faster build.
set -euo pipefail
cd "$(dirname "$0")/.."
flutter pub get
flutter build apk --release --split-per-abi
ls -la build/app/outputs/flutter-apk/*.apk
