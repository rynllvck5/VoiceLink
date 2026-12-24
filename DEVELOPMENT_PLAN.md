# Offline Voice — Development Plan

Each phase ends with a report and waits for owner approval.

## Phase 0 — Project setup (docs + empty project) — DONE
- [x] Project docs created.
- [x] Architecture approved by owner.
- [x] Flutter upgraded to 3.50.4 / Dart 3.14.4 (TD-18).
- [x] Accept Android licenses (`flutter doctor --android-licenses`).
- [x] Create Flutter project in this folder (package `offline_voice`, app ID `com.offlinevoice.app`,
      Android + iOS platforms, display name "Offline Voice").
- [x] Add dependencies with `flutter pub get`; versions recorded in TECHNICAL_DECISIONS.md.
- [x] Install Android SDK platform 37.0 + build-tools 37.0.0; compileSdk 37, minSdk 24.
- [x] Configure Android manifest permissions, foreground-service entry, ProGuard rules.
- [x] Add iOS Info.plist keys + audio background mode; iOS bundle ID `com.offlinevoice.app` (not built).
- Check: `flutter analyze` passes (no issues), debug APK builds (208 MB, template app).

## Phase 1 — Screens with dummy data — DONE (approved by owner on phone, 2026-12-22)
- [x] Approved design implemented: light theme + dark call screen, colors from design.
- [x] Home, Settings (device name + speaker default saved locally), Host Waiting
      (sample QR + instructions + Cancel), QR Scanner layout (placeholder, torch disabled),
      Active Call (status pill, peer name, timer, Mute/Unmute, Speaker, End call,
      confirm dialog on Back, Ended -> Back to Home).
- [x] Simple app state: `CallController` (ChangeNotifier) with demo timer.
- [x] Smoke widget test for the Home screen.
- Check: `flutter analyze` no issues, `flutter test` 1 passed, debug APK built (234 MB).
- [x] Install on a phone and owner visual review: owner said "Phase 1 looks good on my phone".
- Two "Preview call screen (demo)" links were removed in Phase 2.

## Phase 2 — Local signaling + QR pairing (no audio) — BUILT, 2-phone review pending (second phone not with owner yet)
- [x] Local IP detection (`dart:io` NetworkInterface.list, `LocalAddressService`).
- [x] WebSocket server (host), token auth, protocol messages (`SignalingServer`,
      `SignalingClient`, `SessionInfo`, `SignalMessage`).
- [x] Real QR code on host screen (session ID, address, error/retry states).
- [x] Real camera scanner on guest (mobile_scanner, camera permission, torch,
      permission-denied and error states).
- [x] Host and guest reach state "Signaling connected"; temporary dummy offer/answer
      is exchanged over the real connection (`Phase2Probe`; Phase 3 replaces it with WebRTC).
- [x] Unit tests: protocol encode/decode, QR payload validation, bad token rejection,
      bad session ID, busy second guest, sign-in timeout, non-auth first message,
      host close, unreachable host.
- Check: `flutter analyze` no issues, `flutter test` 39 passed, debug APK built.
- [ ] Two phones on one hotspot connect and exchange offer/answer — owner test. (Phase 3 removed
      the dummy SDP; the same two-phone test now checks the real WebRTC call instead.)

## Phase 3 — WebRTC audio call + background call — BUILT, waiting for owner review on 2 phones
- [x] Peer connection with `iceServers: []`, microphone track, offer/answer/ICE over signaling
      (`lib/webrtc/peer_connection_service.dart`, `lib/signaling/phase2_probe.dart` removed).
- [x] Audio constraints (AEC, NS, AGC, mono, 48 kHz requested) and sender `maxBitrate` 32000 bps.
- [x] Local-path check on the selected candidate pair (`lib/webrtc/path_check.dart`, stats +
      selected-pair fallback); a non-local path ends the call with a clear message.
- [x] Call screen connected to the real call: status pill, timer, local addresses, mute,
      speaker, end call, ended reason, Back to Home. Host and join screens open it.
- [x] Microphone permission asked on the host screen (before the QR code) and on the guest
      screen (after scanning), with Allow/Open settings states.
- [x] Background call (`lib/background/call_background_service.dart`): Android foreground
      service type `microphone`, ongoing notification "Offline Voice call in progress" with
      End call, wake lock, Wi-Fi lock, notification permission request, start while app visible.
      iOS: audio background mode already in Info.plist (unverified).
- [x] Unit tests for the local-path check (`test/path_check_test.dart`).
- Check: `flutter analyze` no issues; `flutter test` 50 passed; debug APK built.
- [ ] Real call on 2 phones, both directions at once, internet off.
- [ ] Android hotspot + guest, both hotspot roles, existing router.
- [ ] Screen off / phone locked / another app open — call continues and can be ended
      from the notification.
- [ ] SDP audio values after negotiation (codec, sample rate, channels, AEC/NS/AGC) to record
      from the first real call.

## Phase 4 — Hardening
- Disconnect handling, retry, busy host, expired token, permission errors,
  no-Wi-Fi message, cleanup of resources.
- Check: repeat failure tests on 2 phones.

## Phase 5 — Final delivery
- Release APK build + install instructions.
- iOS build deferred until a Mac is available (steps documented).
- Final testing report, known issues, changelog.

## Future (needs approval, not in v1)
- mDNS/Bonjour discovery, stronger reconnect, diagnostics, accessibility, audio tuning.
