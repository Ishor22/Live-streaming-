# Deployment and release

Nothing has been deployed or published. Do these steps when you are ready.

## 1. Neon
Create a project in a region near your users. Copy the pooled and direct
connection strings, then run the migrations:
```bash
cd backend && npm install
DATABASE_URL_UNPOOLED='postgres://…' npm run migrate
```
Run migrations before deploying code that needs them.

## 2. LiveKit Cloud
Create a project and copy the URL, API key and secret. Under **Settings →
Webhooks** add `https://YOUR-BACKEND/api/livekit/webhook`, signed with the same
API key.

## 3. Vercel
Import the repository with **Root Directory** `backend`. Add the variables from
[ENVIRONMENT.md](ENVIRONMENT.md). Choose the function region closest to Neon.
Check `https://YOUR-BACKEND/api/health`; it reports whether password reset and
push are configured.

## 4. Firebase (push notifications)
Create a project, add an Android app with the application ID in
`app/android/app/build.gradle.kts`, and copy the four values into
`dart_defines.json`. Under **Project settings → Service accounts**, generate a key
and put its JSON in `FIREBASE_SERVICE_ACCOUNT`.

## 5. Email
Create a Resend account, verify your sending domain, set `RESEND_API_KEY` and
`EMAIL_FROM`.

## 6. Android release
1. The application ID is `io.github.ishor22.livestream`. It cannot be changed after
   the first Play upload.
2. Create an upload key and keep it and its passwords backed up:
   ```bash
   keytool -genkeypair -v -keystore upload-keystore.jks -alias upload \
     -keyalg RSA -keysize 2048 -validity 10000
   ```
3. Create `app/android/key.properties` (see ENVIRONMENT.md).
4. Set the version in `app/pubspec.yaml`, then run `scripts/build-android.sh`.
   `dist/` receives the APK and the AAB. The app compiles against
   Android SDK Platform 37, which Gradle downloads if the SDK licences are accepted.

## 7. Before publishing on Google Play
- Have the Terms and Privacy pages (`backend/src/app/terms`, `privacy`) completed
  and legally reviewed. They are drafts, without operator name or contact.
- Provide a public way to request account deletion (Play asks for a URL).
- Complete the Data safety form, content rating and target audience.
- Decide who reviews reports, and how quickly.
- New personal developer accounts must run a closed test before production.
- `docs/play-store-icon-512.png` is a starting point for the store icon.

## 8. Releases and the download page
- `/download` on the backend shows the newest GitHub release. `LiveStream.apk` must
  be attached to it under exactly that name.
- `.github/workflows/release.yml` builds and attaches the APK and AAB when a `v*` tag
  is pushed. Add the repository secrets `ANDROID_KEYSTORE_BASE64`,
  `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS` and `ANDROID_KEY_PASSWORD`
  (`base64 -w0 upload-keystore.jks` gives the first). Optionally set the repository
  variable `API_BASE_URL`.
- Before tagging, raise `version` in `app/pubspec.yaml`, including the number after `+`.
- Vercel runs database migrations during each production build (`vercel-build`).
