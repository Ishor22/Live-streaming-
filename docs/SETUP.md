# Setup and local development

## Requirements
- Flutter 3.50+ and the Android SDK (Android Studio installs both SDK and JDK)
- Node.js 22+
- PostgreSQL 16+ (local) or a Neon database
- A LiveKit server: LiveKit Cloud, or `livekit-server --dev` locally

## Backend
```bash
cd backend
npm install
cp .env.example .env.local          # fill in values, see ENVIRONMENT.md
set -a; . ./.env.local; set +a      # the scripts read the shell environment
npm run migrate
npm run dev                         # http://localhost:3000
```

## App
```bash
cd app
flutter pub get
cp dart_defines.example.json dart_defines.json   # set API_BASE_URL
flutter run --dart-define-from-file=dart_defines.json
```
A phone cannot reach your computer's `localhost`. With a phone on USB, use
`adb reverse tcp:3000 tcp:3000` and `API_BASE_URL=http://localhost:3000`.
Plain `http` works only in debug builds. A local LiveKit server must also be
reachable from the phone, so LiveKit Cloud is simpler for device testing.

## Tests
```bash
cd app && flutter analyze && flutter test
# Re-render docs/screenshots:
flutter test test/screenshots_test.dart --dart-define=SCREENSHOTS=true --update-goldens

cd backend && npm run typecheck && npm run build
TEST_PG_URL=postgres://postgres:postgres@127.0.0.1:5432/postgres \
LIVEKIT_BIN=/path/to/livekit-server npm test
```
The backend tests drop and recreate a database named `livestream_test`. They use
ports 3100, 3101 and 7880–7882.

## Making an admin
Register in the app, then:
```bash
DATABASE_URL=... npm run create-admin -- you@example.com
```
