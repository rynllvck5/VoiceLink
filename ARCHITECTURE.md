# Offline Voice — Architecture (Proposal)

Status: APPROVED — owner approved the architecture and Phase 1. Phase 2 is built (2-phone test pending). Phase 3 is built (phone test pending).
Last update: 2026-12-22

## 1. Big picture

One Flutter app with two roles.

```
 Host phone                         Guest phone
 +-----------------------+          +-----------------------+
 |  UI screens           |          |  UI screens           |
 |  CallController       |          |  CallController       |
 |                       |          |                       |
 |  Signaling server  <--+-- local -+--> Signaling client  |
 |  (WebSocket, token)   |  Wi-Fi   |  (scans QR first)     |
 |                       |          |                       |
 |  WebRTC peer  <-------+-- local -+--> WebRTC peer        |
 +-----------------------+  audio   +-----------------------+
```

- No server outside the two phones.
- The host phone runs a small signaling service while it waits.
- After signaling, voice goes directly between the two WebRTC peers.

## 2. Connection flow

1. Host: user taps "Create Connection".
2. Host: app asks for microphone permission.
3. Host: app finds its local Wi-Fi IPv4 address and opens WebSocket server on a free port.
4. Host: app makes random Session ID (8 chars) and random Token (128 bits).
5. Host: app shows QR with: version, IP, port, Session ID, Token (JSON, ~100 chars).
6. Guest: user taps "Join Connection", app asks for camera permission, opens scanner.
7. Guest: scans QR, validates fields (version, private IP, port range, token length).
8. Guest: opens WebSocket to host, sends `auth` message within 5 s.
9. Host: checks Session ID and Token. Wrong → close. Right → `auth_ok`.
10. Host: creates WebRTC peer connection, adds microphone track, creates offer, sends `offer`.
11. Guest: creates peer connection, adds microphone track, sets remote offer, sends `answer`.
12. Both: send `ice` messages as local candidates appear.
13. Both: ICE connects. App checks the selected candidate pair is a local address.
14. Both: show call screen with status "Connected" and timer.
15. Either: End Call sends `bye`, closes peer connection, closes signaling, forgets token.

### Signaling protocol (JSON over WebSocket, text frames)

| Message | Direction | Fields |
|---|---|---|
| `auth` | Guest → Host | `v`, `sid`, `tok`, `name` (guest device name, optional) |
| `auth_ok` | Host → Guest | `v`, `name` (host device name, optional) |
| `offer` | Host → Guest | `sdp` (type + sdp string) |
| `answer` | Guest → Host | `sdp` |
| `ice` | Both | `candidate` (candidate string, sdpMid, sdpMLineIndex) |
| `bye` | Both | `reason` |
| `error` | Both | `code`, `message` |

Rules:
- First message must be `auth`. Anything else, or timeout (5 s) → close.
- Only one guest at a time. A second connection gets `error` + close.
- Unknown message types are ignored or close the connection.
- Token is discarded on session end. A new session makes a new token.
- Messages are size-limited (for example 64 KB for SDP, 4 KB for others).

QR payload (JSON text, about 100 characters):
`{"v":1,"ip":"192.168.43.1","port":51234,"sid":"AB12CD34","tok":"<32 hex>"}`
- `v` = 1, `ip` = private IPv4 (10/8, 172.16/12, 192.168/16, 169.254/16), 
  `port` = 1024–65535, `sid` = 8 chars `A-Z0-9`, `tok` = 32 lowercase hex chars.

Error codes sent by the host: `invalid_token`, `busy`, `auth_required`, `timeout`,
`bad_message`, `version`.

Phase 2 note: after `auth_ok` the host sent a temporary dummy offer/answer for the Phase 2
connection test. Phase 3 removed it. The host now sends the real WebRTC `offer`, the guest
replies with the real `answer`, and both send `ice` messages as candidates appear.

## 3. Local-only WebRTC (implemented in Phase 3)

- Create peer connection with `iceServers: []` (no STUN, no TURN).
- Use `getUserMedia` audio only: echo cancellation, noise suppression, automatic gain control,
  mono, 48 kHz target. The real values are in the SDP; to be reported after the phone test.
- Opus is WebRTC's default audio codec. Bitrate: the sender `maxBitrate` is set to 32000 bps.
  If the phone rejects the change, WebRTC keeps its default bitrate (documented).
- Path check: read `getStats()`, find the selected candidate pair, confirm both addresses
  are private/local. Fallback: the selected candidate pair event, parsed from the candidate
  text. If not local, or no pair can be found after 5 attempts → end call with
  "Not a local connection. The call was ended."
- Connection state events (`connected`, `disconnected`, `failed`, `closed`) drive the UI.
  Disconnected shows "Reconnecting…" with a 10 s grace timer.
- On `failed` or timeout (15 s to connect, 10 s to reconnect): end call, show the reason.
- Implementation files: `lib/webrtc/peer_connection_service.dart`,
  `lib/webrtc/path_check.dart`, `lib/webrtc/hotspot_relay.dart`,
  `lib/state/call_controller.dart`.
- Android audio routing: communication mode, voice call stream, voice communication usage,
  speech content type, audio focus managed; speakerphone follows the Speaker button and the
  Settings default. `Helper.clearAndroidCommunicationDevice` is not needed because Android
  audio stops when the peer connection is closed (AudioSwitchManager).

## 3b. Background call (v1 requirement)

Goal: the call continues with the screen off, the phone locked, or another app open.

Android:
- When the call becomes active (mic permission granted, app visible), start a foreground
  service with type `microphone` and a wake lock.
- The service shows a permanent notification: "Offline Voice call in progress" with an
  End call button. Tapping it returns to the call screen.
- End call (from the app or the notification) or any error stops the service and the mic.
- Ask for notification permission on Android 13+ when the user creates or joins a call.
- Permissions: `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_MICROPHONE`, `POST_NOTIFICATIONS`.
- Implementation: `flutter_foreground_task` ^11.0.3 (Flutter is now 3.50.4). Done in Phase 3:
  `lib/background/call_background_service.dart`. The service starts when the call screen
  opens (app visible), with wake lock and Wi-Fi lock, a low-importance ongoing notification
  "Offline Voice call in progress" / "Call with <name>" and an "End call" button. The button
  sends a message to the app; the call controller ends the call, stops the service, stops
  the microphone track, sends `bye` and closes the peer connection.
- Note: some phone brands (for example Xiaomi, Huawei) may stop background work unless
  the user allows "no battery restrictions". We can show a help note in Settings.

iOS (kept ready, not built):
- `UIBackgroundModes` = `audio`. The audio session starts while the app is visible.

## 4. UI states

`idle` → `hostWaiting` → `connecting` → `negotiating` → `connected` → `ended`
`idle` → `scanning` → `connecting` → `negotiating` → `connected` → `ended`

Each state gives a plain text status and a clear action (Cancel, Retry, End Call).

## 5. Proposed folder structure

```
lib/
  main.dart                 entry point
  app.dart                  MaterialApp, theme, routes
  config/                   app_colors.dart, app_config.dart (version, timeouts, limits)
  models/                   session_info.dart (QR payload + validation), call_status.dart
  signaling/                protocol.dart, signaling_server.dart, signaling_client.dart
  webrtc/                   peer_connection_service.dart, path_check.dart, hotspot_relay.dart
  background/               call_background_service.dart
  state/                    call_controller.dart (ChangeNotifier)
  services/                 local_address.dart, settings_service.dart, permissions (Phase 3)
  screens/
    home/                   home_screen.dart, settings_screen.dart
    host/                   host_waiting_screen.dart
    join/                   qr_scan_screen.dart
    call/                   call_screen.dart, call_controls.dart
  widgets/                  shared small widgets (status badge, primary button)
test/
  protocol_test.dart        message encode/decode and validation
  session_info_test.dart    QR payload validation
  signaling_test.dart       server + client over loopback (auth, offer/answer, busy, timeout)
  widget_test.dart          Home smoke test
```

Screen files are split into small widgets only where it helps readability.
No extra abstraction layers.

## 6. Dependencies

| Package | Version | Use |
|---|---|---|
| `flutter_webrtc` | ^1.8.0 | voice media, peer connection |
| `qr_flutter` | ^4.1.0 | draw the QR code |
| `mobile_scanner` | ^7.5.0 | scan the QR code (bundled ML Kit, offline) |
| `permission_handler` | ^13.1.1 | microphone/camera permission requests |
| `shared_preferences` | ^2.5.6 | local settings (device name, speaker preference) |

Plus, for background calls on Android: `flutter_foreground_task` ^11.0.3
(needs Flutter 3.44+; we now have 3.50.4; see TD-16 and TD-18).

No state-management, HTTP, or backend packages. WebSocket server/client and IP lookup
use `dart:io` (built into Dart).

## 7. Platform configuration (planned)

Android (`android/app/src/main/AndroidManifest.xml`):
- Permissions: `INTERNET`, `ACCESS_NETWORK_STATE`, `CHANGE_NETWORK_STATE`,
  `RECORD_AUDIO`, `CAMERA`, `MODIFY_AUDIO_SETTINGS`.
- Camera and microphone as `uses-feature ... required="false"`.
- ProGuard rules from flutter_webrtc for release APK.
- Background call: `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_MICROPHONE`, `POST_NOTIFICATIONS`;
  foreground service with type `microphone` (see section 3b).
- Application ID: `com.offlinevoice.app`. minSdk 24, target/compile 36.

iOS (`ios/Runner/Info.plist`, kept ready, not built):
- `NSMicrophoneUsageDescription`, `NSCameraUsageDescription`,
  `NSLocalNetworkUsageDescription` (plain English reason text).
- Spoken/English interface only in v1.

## 8. Security and privacy notes

- Session token: `Random.secure()`, 128 bits, per session, invalid after session.
- Unauthorized requests are rejected and logged in-app (no personal data).
- Media is encrypted by WebRTC DTLS-SRTP.
- Signaling is plain WebSocket inside the local network. Limitation: someone with access
  to the same local network could read signaling messages (SDP/ICE), but cannot join
  without the token. Recommendation: keep this limitation documented; optional future
  hardening could add encryption to signaling. Not required for v1.
- No recordings, no analytics, no internet calls from our code.
- Note: `INTERNET` permission is required by Android for local TCP sockets and WebRTC.
  It does not mean the app uses the internet. Verified by testing with internet off.

## 9. Settings (v1, local only)

- Device name (displayed to the other device, default "My Phone").
- Speaker on/off default for calls.
- Both stored with `shared_preferences`.

## 10. Error handling

- Permission denied → clear message with "Open Settings" hint where possible.
- No Wi-Fi/local address → message: connect to Wi-Fi or hotspot first.
- Guest cannot reach host (timeout 10 s) → "Cannot reach device. Check Wi-Fi / scan again".
- Wrong/expired token → "Session is no longer valid. Scan a new QR code."
- Second guest → host ignores it; second guest sees "Host is busy".
- ICE failed/timeout (15 s) → "Could not connect. Try again."
- Non-local path detected → call ends with explicit message.
- Any screen exit/dispose closes sockets, peer connection and microphone.

## 11. Testing strategy

- Phase 1–2: `flutter analyze`, unit tests for protocol encode/decode and QR validation.
- Phase 2: two phones connect and exchange messages, no audio yet.
- Phase 3: two phones voice call; test both hotspot roles and a router; test with internet off.
- Phase 4: wrong token, second guest, hotspot off, app closed on one phone, reconnect.
- Emulator only for UI checks; real-phone tests are the proof.
- All test results go to `TESTING_REPORT.md` with date and device names.
