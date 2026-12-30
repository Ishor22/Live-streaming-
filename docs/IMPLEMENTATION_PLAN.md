# Implementation plan

## Inspection
The repository was empty (no commits), so this is a new build.

## Layout
| Path | Contents |
|---|---|
| `app/` | Flutter Android app |
| `backend/` | Next.js (App Router) API for Vercel, SQL migrations, tests |
| `docs/` | Plan, setup, deployment, environment variables, API, testing report |

## Architecture
```
Flutter app ──HTTPS──► Next.js API (Vercel) ──► Neon Postgres
     │                      │ server SDK (secret stays here)
     └──── WebRTC ────► LiveKit Cloud ◄──webhooks── back to the API
                        Firebase Cloud Messaging ◄── API (go-live pushes)
```

Key decisions:
- **The server owns every write.** Viewers get subscribe-only LiveKit tokens with
  `canPublishData: false`. Comments and likes go to the API, are checked and stored,
  then broadcast into the room with the LiveKit server SDK.
- **A stream is `live` only after the server sees the host's published track.**
  Webhooks plus reconciliation on read end abandoned streams.
- **Auth:** email + password (scrypt), 15-minute access JWT, rotating refresh token
  stored hashed. Suspension takes effect on the next request.
- **Images** (avatars, live thumbnails) are small, size-limited blobs in Postgres, so
  no extra storage service is needed.
- **Optional services fail honestly.** Without email or Firebase settings, the
  related feature reports that it is not configured.

## Phases
1. Database schema and migrations.
2. API: auth, profiles, social, streams, tokens, comments, likes, reports, admin, webhooks.
3. API integration tests against real Postgres and a real local LiveKit server.
4. Flutter app, screen by screen against the reference image.
5. Flutter analysis, tests and rendered screenshots.
6. APK and AAB builds.
7. Documentation and testing report.

## Differences from the reference image
- **Gift button** omitted (excluded from version 1).
- **Google/Facebook sign-in buttons** omitted: not requested, and they would be
  non-working buttons.
- **Photos of people** are not copied. Real avatars and thumbnails are shown, with
  placeholders when there is none.
- **"Live Videos"** lists stream history. Recording and playback are not in scope.

## Additions
Account deletion and user blocking, because Google Play requires them for apps with
accounts and user-generated content.

## Not done without approval
No deployment, publishing, or creation of Neon, Vercel, LiveKit or Firebase resources.
