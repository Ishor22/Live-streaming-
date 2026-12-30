# Testing report

## Production deployment (first attempt)
| Check | Result |
|---|---|
| https://livestream-wheat-five.vercel.app `/`, `/download`, `/privacy`, `/terms` | Load (HTTP 200) |
| `/api/health`, `/api/streams` | **Fail (HTTP 500): no database connected yet** |
| Registration, login, streaming, comments in production | **Not tested** |
| APK download link | **Fails (HTTP 404): no GitHub release yet** |
| Release APK and AAB | Built; APK signature verified as the release key, not the debug key |
| Signed APK on the Android emulator | Installs and launches; the emulator has no internet, so it shows the offline screen |

The emulator results below are from the earlier build against a local server.

## Summary
| Area | Result |
|---|---|
| Backend type check and production build | Pass |
| Backend integration tests | 16 of 16 pass |
| Flutter analysis | No issues (SDK Material deprecation notices suppressed) |
| Flutter tests | 13 pass, 1 skipped (screenshot rendering) |
| Android release APK / AAB | See production deployment above |
| End-to-end run on an Android emulator | Main flows pass, see below |
| Testing on real Android devices | **Not done** |

## Backend integration tests
Real HTTP against the production build, real PostgreSQL 16, and a real
open-source LiveKit server 1.14.1 on the same machine. Hosts and viewers are
LiveKit Node clients publishing synthetic video and audio.

Covered: registration, duplicate and weak input, password hashing, login rate
limit, refresh rotation and reuse, logout, password reset (with a stand-in email
server), guest restrictions, profile and avatar checks, follow and block, account
deletion, webhook signatures; a stream is listed only once tracks are published;
three viewers receive audio and video; viewers cannot publish; comments, likes,
comment removal and end events reach the room; go-live notifications; reconnect
grace period; admin permissions, reports, termination and suspension.

A race found by these tests (`start` arriving before LiveKit registered the track)
was fixed and the suite then passed four times in a row.

## App tests
Token refresh and session loss, link and login redirects, room event handling,
count formatting, guest browsing, login returning to the original page,
registration validation, and layout without overflow at 320×568, 360×780 and
800×1280. Screens rendered from test data are in `docs/screenshots/`.

Bugs found and fixed: the login page reappeared after signing in from another
page, and login and registration footers overflowed on narrow screens.

## Emulator run
Android 11 x86_64 emulator without hardware acceleration, against the local
backend, PostgreSQL and LiveKit server. It used a test build that allows plain
HTTP and points at the local machine.

Passed:
- A release build launches; home lists a live stream.
- A `livestream://live/<id>` link opens the stream.
- A guest receives and sees live video, the viewer count and a new comment.
- Tapping the comment box as a guest opens Login; after signing in the app
  returns to the same stream with commenting enabled.
- Go Live: virtual camera preview, title, start, thumbnail upload, viewer count
  and timer; End Live asks for confirmation and the server marks the stream ended.

In 20 seconds a second client received audio normally from the emulator host, but
only 5 video frames at 180x320. Software video encoding in the emulator is the
likely cause, but that is not established. **Check video smoothness on a real
phone first.**

Camera and microphone permissions were granted from the command line, so the
permission dialogs were not exercised. Flip and Mic were shown but not verified.

Bugs found and fixed: the Reconnect button after a failed join could not be
tapped; a stale error could hide video that had arrived; LiveKit's default
10-second timeouts were too short for a slow device (now 25 seconds); "1 viewers".
The shading behind the broadcast controls was added after this run and has not
been seen on a device or emulator.

## Not tested
These need a device or your service accounts:
- Release signing with your own key
- Real camera and microphone, permission dialogs, camera switching, mute
- Audio playback, speaker and Bluetooth
- Backgrounding, network switching, calls arriving during a broadcast
- Push delivery through Firebase; real reset email
- LiveKit Cloud, Neon and Vercel
- Battery, memory and data use; many concurrent viewers

## Device checklist
Use two phones, one of them on mobile data.
1. Install the APK. Browse and open a live as a guest; read comments.
2. Tap like, follow and comment as a guest; sign in; confirm you return to the stream.
3. Register with a photo. Log out, log in, reset the password.
4. Go Live: deny permissions, then allow them. Switch cameras, mute, set a title.
5. Watch from the second phone: picture, sound, comments, hearts, viewer count.
6. Turn Wi-Fi off for 10 seconds on each side; both should recover.
7. Press Home while broadcasting: viewers see a pause; return and it resumes.
8. Force-close the broadcasting app: the stream ends within about two minutes.
9. End Live and confirm viewers see that it ended.
10. Follow, go live, and check the push notification opens the stream.
11. Broadcast for 30 minutes and note battery, heat and data use.

## Known limitations
- Broadcasting pauses camera and microphone when the app is not on screen.
- Past broadcasts are listed but not recorded or replayable.
- Shared links open a web page with an "open in app" button; verified
  `https` app links need your own domain.
