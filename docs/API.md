# API, database and administration

All paths are under `/api`. JSON in and out. Signed-in calls send
`Authorization: Bearer <accessToken>`. Errors look like
`{"error":{"code":"…","message":"…"}}`.

## Public (guests)
| Method and path | Purpose |
|---|---|
| `GET /streams?q=&tag=` | Live broadcasts |
| `GET /streams/:id` | One stream |
| `POST /streams/:id/token` | Subscribe-only LiveKit token |
| `GET /streams/:id/comments?after=` | Comments |
| `GET /streams/:id/viewers` | Viewer count and signed-in viewers |
| `GET /hashtags?q=` | Hashtags in live titles |
| `GET /users?q=`, `/users/:id`, `…/streams`, `…/followers`, `…/following` | Creators |
| `GET /media/:id` | Avatar or thumbnail |

## Accounts
`POST /auth/register · login · refresh · logout · forgot-password · reset-password · change-password`

## Signed in
| Method and path | Purpose |
|---|---|
| `GET/PATCH/DELETE /me`, `PUT /me/avatar` | Profile and account deletion |
| `GET /me/streams · liked · following · blocks · notifications`, `POST /me/notifications`, `POST /me/devices` | Own data |
| `PUT/DELETE /users/:id/follow`, `…/block` | Follow, block |
| `POST /streams`, `POST /streams/:id/start · end`, `PUT /streams/:id/thumbnail` | Broadcasting |
| `POST /streams/:id/comments · likes`, `DELETE /comments/:id` | Interaction |
| `POST /reports` | Report a user, stream or comment |

`POST /livekit/webhook` is called by LiveKit and checks its signature.

## Room events
The server sends these to the room on topic `events`: `comment`,
`comment_deleted`, `likes`, `ended`. Apps cannot publish data.

## Administration
Every `/admin` route requires `role = 'admin'`, and actions are written to
`admin_audit_log`.

| Method and path | Purpose |
|---|---|
| `GET /admin/users?q=&offset=` | Find users |
| `PUT/DELETE /admin/users/:id/suspend` | Suspend (body `{reason}`) or restore |
| `GET /admin/streams?status=` | List streams |
| `POST /admin/streams/:id/terminate` | End a broadcast |
| `GET /admin/reports?status=`, `PATCH /admin/reports/:id` | Review reports |
| `GET /admin/audit` | Audit log |

There is no admin web interface yet. One can be added under
`backend/src/app/admin` on top of these routes. Example:
```bash
TOKEN=$(curl -s https://YOUR-BACKEND/api/auth/login -H 'content-type: application/json' \
  -d '{"email":"…","password":"…"}' | jq -r .accessToken)
curl -H "Authorization: Bearer $TOKEN" https://YOUR-BACKEND/api/admin/reports
```

## Database
Schema: `backend/migrations/001_init.sql`. Add changes as `002_*.sql`; never edit
an applied file.

For version 2 (coins, gifts, wallet, payments): add new tables keyed on
`users.id` and `streams.id`, with an append-only ledger for balances. No existing
table needs to change, and no such tables exist now.

## Limits of this design
- Viewer counts and stale-stream cleanup are reconciled when lists are requested,
  for up to 100 active streams. Beyond that, move reconciliation to a scheduled job.
- Lists are capped (100 streams, 50 search results, 200 followers) without paging.
- Images are stored in Postgres. Move to object storage if volume grows.
