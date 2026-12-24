# Changelog

## 2026-12-24 — Version 1.0.1: background call fix, new icon, Home cleanup
- Background call fixed: `CallBackgroundService` started with `stopWithTask: true`; in
  `flutter_foreground_task` 11.0.3 that option stops the foreground service as soon as the
  activity pauses (screen off, app switch, Home). The call then ended a few seconds later.
  Now `stopWithTask: false` and `android:stopWithTask="false"` in the manifest, so the service
  (with wake lock and Wi-Fi lock) stays alive until the call ends or "End call" is tapped in
  the notification. Phone check PENDING.
- Home screen: removed the "Not connected / Ready when both phones share a network." status card
  (it never changed and had no function). Added a new `icon.png` in the root folder:
  regenerated `assets/icon/` and all launcher icons (Android legacy + adaptive with background
  `#DFDEE3`; iOS unverified).
- Version 1.0.1 (build 2). New release signing: `android/key.properties` + keystore (not in git);
  release builds use that key, with a fallback to the debug key only if the file is missing.
- Feedback screen and app version text updated to 1.0.1.
- Public repository files: new README, docs cleaned of device serial numbers.

## 2026-12-24 — Hotspot call PASS, rename to VoiceLink, new icon, feedback screen
- Hotspot call test on the two phones: PASS (owner confirmed). Both hotspot roles work.
- Renamed the app to **VoiceLink** (Android label, iOS display name, app title, Home / Settings /
  notification / permission text, QR error text). Package `offline_voice` and app ID
  `com.offlinevoice.app` stay the same, so the new build installs over the old one.
- New launcher icon from the owner's `icon.png`: copies in `assets/icon/` (square 1024 px,
  adaptive foreground). Generated with `flutter_launcher_icons` 0.14.4 for Android (legacy +
  adaptive, background `#E5E4E9`) and iOS (unverified, no Mac).
- New "Send feedback" screen (button on Home and item in Settings): type, message, optional app
  and phone info; Send opens the email app with a ready message to `abuan.dev5@gmail.com`.
  New `lib/services/feedback_mail.dart`, `lib/screens/home/feedback_screen.dart`; new dependency
  `url_launcher` 6.3.2; new test `test/feedback_mail_test.dart`.
- Checks: `flutter analyze` no issues; `flutter test` 59 passed; debug APK built and installed on
  both phones.
- NOT YET: phone check of the new icon, the VoiceLink name and the feedback screen.

## 2026-12-24 — Phase 3 phone test, fixes, hotspot relay (hotspot phone test pending)
- 2-phone test on the same Wi-Fi network (`192.168.100.x`): PASS. Call connected; mute,
  speaker and End call worked. The Phase 3 "m-lines" failure from the first try did not happen
  again after both phones had the same build.
- Found: when one of the two phones shares its Wi-Fi hotspot, WebRTC on that phone gathers only
  loopback candidates (Android does not list the hotspot interface `ap0`). The call timed out
  with "Could not connect. Try again." on both phones.
- Bug fixed: "Back to Home" showed a black screen. `CallScreen._goHome` now closes only the call
  screen; the screen below it (waiting or scanner) closes itself and returns to Home.
- New feature: hotspot mode. New `lib/webrtc/hotspot_relay.dart` runs a small UDP relay on the
  phone that shares the hotspot (`HotspotRelay.detect()` returns null on a normal Wi-Fi phone, so
  that path is unchanged). Local loopback candidates are sent with the hotspot IP and a relay
  port; remote candidates are given to the peer connection as loopback relay addresses.
  `PeerConnectionService` uses the relay in `initialize`, local candidates, remote candidates,
  path addresses and `dispose`. `PathCheck.isLocalAddress` now accepts IPv4 loopback
  (`127.0.0.0/8`), which the relay path uses. Debug-only `[OV]` log lines added for candidates,
  peer state and the relay.
- New test: `test/hotspot_relay_test.dart` (candidate text helpers). `test/path_check_test.dart`
  now also checks loopback addresses.
- Checks: `flutter analyze` no issues; `flutter test` 55 passed; debug APK built and installed on
  both phones.
- NOT YET: hotspot-phone call test on the phones (phone test of the relay is pending).

## 2026-12-22 — Phase 3: WebRTC audio call + background call (built, awaiting 2-phone review)
- New: `lib/webrtc/peer_connection_service.dart` (local-only peer connection: `iceServers: []`,
  microphone track with AEC/NS/AGC/mono/48 kHz requested, sender `maxBitrate` 32000 bps,
  offer/answer/ICE helpers, speakerphone routing, Android communication audio mode).
- New: `lib/webrtc/path_check.dart` (selected ICE candidate pair from `getStats()` with
  selected-pair-event fallback; both addresses must be private/link-local).
- New: `lib/background/call_background_service.dart` (Android foreground service type
  `microphone`, ongoing notification "Offline Voice call in progress" with End call button,
  wake lock and Wi-Fi lock, notification permission request; `flutter_foreground_task` 11.0.3).
- Rewrote `lib/state/call_controller.dart`: real call — offer/answer/ICE over signaling,
  15 s connect timeout, local-path check before "Connected", timer, mute, speaker, end call
  sends `bye` and releases everything, "Reconnecting…" with 10 s grace, ended reason.
- Rewrote `lib/screens/call/call_screen.dart` to use the real controller; host and join screens
  hand over signaling and open the call screen.
- Microphone permission on the host waiting screen and the join screen with Allow/Open settings.
- Removed `lib/signaling/phase2_probe.dart` (dummy offer/answer).
- New test: `test/path_check_test.dart` (stats/candidate address checks).
- Checks: `flutter analyze` no issues; `flutter test` 50 passed; debug APK built (245 MB,
  245,440,440 bytes).
- NOT YET: any phone test for Phase 2 or Phase 3 (second phone not with owner yet).

## 2026-12-22 — Project start (Phase 0, docs only)
- Inspected folder and build environment. No existing app code found.
- Created project documents: PROJECT_REQUIREMENTS.md, ARCHITECTURE.md (proposal),
  DEVELOPMENT_PLAN.md, TECHNICAL_DECISIONS.md, TESTING_REPORT.md, KNOWN_ISSUES.md,
  CHANGELOG.md.
- No application code written yet.

## 2026-12-22 — Requirement update: background call in v1
- Owner decision D-14: call must continue with screen off or phone locked.
- Added background-call design (ARCHITECTURE.md section 3b), decisions TD-16/17/18.
- Flutter upgraded 3.29.2 → 3.50.4 (Dart 3.14.4), approved by owner.
  Pre-existing SDK build folder (packages/flutter_tools/gradle/bin) moved to a temp backup.

## 2026-12-22 — Phase 0: project setup (done)
- Accepted Android licenses; installed Android SDK platform 37.0 and build-tools 37.0.0.
- Created Flutter project `offline_voice` (app ID `com.offlinevoice.app`, Android + iOS) in this folder.
- Added packages: flutter_webrtc 1.8.0, qr_flutter 4.1.0, mobile_scanner 7.5.1,
  permission_handler 13.1.1, shared_preferences 2.5.6, flutter_foreground_task 11.0.3.
- Android: permissions, foreground service (type microphone), minSdk 24, compileSdk 37,
  ProGuard rules for flutter_webrtc, app label "Offline Voice".
- iOS: microphone/camera/local-network texts, audio background mode, bundle ID.
- Checks: `flutter analyze` no issues; debug APK built (208 MB, template app). No app screens yet.

## 2026-12-22 — Phase 1: screens with dummy data (done, approved on phone)
- Theme and colors per approved design: light theme for Home/Settings/Waiting/Scanner, dark call screen.
- New: app.dart, config/app_colors.dart, theme/app_theme.dart, models/call_status.dart,
  state/call_controller.dart, services/settings_service.dart, widgets/status_pill.dart,
  screens/home (home, settings), screens/host/host_waiting_screen.dart,
  screens/join/qr_scan_screen.dart, screens/call (call_screen, call_controls).
- Replaced template lib/main.dart and test/widget_test.dart (Home smoke test).
- Demo only: sample QR, fake peer and timer, UI-only mute/speaker/end. No network, camera or audio yet.
- Checks: `flutter analyze` clean, `flutter test` 1 passed, debug APK 234 MB.
- Owner installed it on a phone and approved Phase 1: "Phase 1 looks good on my phone."

## 2026-12-22 — Phase 2: local signaling + QR pairing (built, awaiting 2-phone review)
- New: config/app_config.dart, models/session_info.dart, signaling/protocol.dart,
  signaling/signaling_server.dart, signaling/signaling_client.dart,
  signaling/phase2_probe.dart (temporary dummy offer/answer), services/local_address.dart.
- Host screen now starts a real local WebSocket server (any IPv4, free port), finds the
  phone's private Wi-Fi IPv4 address, makes a random session ID and 128-bit token, and shows
  the real QR code, session ID and address. Shows loading, no-Wi-Fi and error states with
  Try again. On join it shows "Signaling connected" and the guest device name.
- Join screen now uses the real camera (mobile_scanner, bundled ML Kit, QR only), asks for
  camera permission with a clear denied screen and Open settings, enables the torch button,
  checks the scanned QR payload, connects to the host with token auth and shows connecting,
  connected and error states.
- Signaling rules: first message must be `auth` within 5 s; one guest at a time (second gets
  `busy`); wrong session ID or token gets `invalid_token`; message size limits 4 KB control
  and 64 KB SDP; unknown/malformed messages are refused; token is discarded on session end.
- Removed both "Preview call screen (demo)" links. Phase 2 exchanges a temporary dummy
  offer/answer (`Phase2Probe`) to prove the real connection; Phase 3 replaces it with WebRTC.
- New tests: test/protocol_test.dart, test/session_info_test.dart, test/signaling_test.dart.
- Checks: `flutter analyze` no issues; `flutter test` 39 passed; debug APK built (245 MB).
- NOT YET: 2-phone hotspot test (T-04a). Audio is still not present (Phase 3).
