#!/usr/bin/env bash
# Builds the release APK and AAB into dist/. Needs app/dart_defines.json.
set -euo pipefail
cd "$(dirname "$0")/../app"
[ -f dart_defines.json ] || { echo "Create app/dart_defines.json (see dart_defines.example.json)"; exit 1; }
[ -f android/key.properties ] || echo "WARNING: no android/key.properties - builds are debug-signed and Play will reject them."
flutter pub get
flutter build apk --release --dart-define-from-file=dart_defines.json
flutter build appbundle --release --dart-define-from-file=dart_defines.json
mkdir -p ../dist
cp build/app/outputs/flutter-apk/app-release.apk ../dist/
cp build/app/outputs/bundle/release/app-release.aab ../dist/
ls -lh ../dist
