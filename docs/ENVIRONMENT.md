# Environment variables

## Backend (Vercel project settings, or `backend/.env.local`)
| Name | Required | Purpose |
|---|---|---|
| `DATABASE_URL` | yes | Neon **pooled** connection string |
| `DATABASE_URL_UNPOOLED` | for migrations | Neon direct connection string |
| `JWT_SECRET` | yes | Signs access tokens; 32+ random characters |
| `LIVEKIT_URL` | yes | `wss://…livekit.cloud`; sent to the app |
| `LIVEKIT_API_KEY` | yes | Server only |
| `LIVEKIT_API_SECRET` | yes | Server only. Never put it in the app |
| `RESEND_API_KEY`, `EMAIL_FROM` | for password reset | Email provider and verified sender |
| `FIREBASE_SERVICE_ACCOUNT` | for push | Service-account JSON, one line |
| `HOST_GRACE_SECONDS` | no (60) | How long a disconnected host may return |
| `RECONCILE_INTERVAL_MS` | no (5000) | Minimum gap between LiveKit status checks |

## App (`app/dart_defines.json`, compiled into the APK)
| Name | Required | Purpose |
|---|---|---|
| `API_BASE_URL` | yes | Backend URL, no trailing slash |
| `FIREBASE_API_KEY`, `FIREBASE_APP_ID`, `FIREBASE_SENDER_ID`, `FIREBASE_PROJECT_ID` | for push | From the Firebase Android app's settings |

These Firebase values identify the app and are not secrets. No secret belongs in
this file.

## Signing (`app/android/key.properties`, never committed)
```properties
storeFile=/absolute/path/upload-keystore.jks
storePassword=…
keyAlias=upload
keyPassword=…
```
