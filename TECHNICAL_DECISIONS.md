# Offline Voice — Technical Decisions

Record of decisions with reasons. Status values: Proposed, Approved, Rejected, Replaced.

| ID | Topic | Decision | Status | Reason / Notes |
|---|---|---|---|---|
| TD-01 | Framework | Flutter 3.50.4, Dart 3.14.4 (upgraded from 3.29.2 on 2026-12-22) | Approved | Upgrade approved by owner and done. See TD-18. |
| TD-02 | WebRTC | `flutter_webrtc` ^1.8.0 | Approved | Latest stable (pub.dev, Dec 2026). Needs Dart >= 3.3. Android + iOS supported. |
| TD-03 | QR display | `qr_flutter` ^4.1.0 | Approved | Used in Phase 2 with error correction level M. Pure Dart, no native code, no internet. |
| TD-04 | QR scanning | `mobile_scanner` ^7.5.0 (resolves 7.5.1) | Approved | Used in Phase 2: QR format only, camera permission via permission_handler, torch button. Bundled ML Kit works offline (app size +3–10 MB). |
| TD-05 | Runtime permissions | `permission_handler` ^13.1.1 | Approved | Used in Phase 2 for camera permission and Open settings; Phase 3 adds microphone permission on the host screen (before the QR) and on the guest screen (after scanning). Notification permission (Android 13+) uses `flutter_foreground_task`. |
| TD-06 | Local settings | `shared_preferences` ^2.5.6 (SharedPreferencesAsync API) | Approved | Used in Phase 1/2 for device name (sent in auth) and speaker default. |
| TD-07 | State management | Flutter built-in `ChangeNotifier` + `ListenableBuilder` | Approved | Used in Phase 1 call screen; Phase 2 screens use StatefulWidget state. |
| TD-08 | Signaling transport | WebSocket over TCP inside the app (`dart:io` HttpServer + WebSocketTransformer) | Approved | Implemented in Phase 2: host binds `InternetAddress.anyIPv4` port 0 (free port), one guest at a time, 5 s auth timeout. |
| TD-09 | Signaling security | Random 128-bit token per session, checked as the first message | Approved | Implemented in Phase 2: random 8-char session ID + 32-char hex token (`Random.secure`), compared without early exit; token discarded on close; wrong token/session ID -> error `invalid_token` + close. |
| TD-10 | Local IP detection | `dart:io` NetworkInterface.list | Approved | Implemented in Phase 2: private IPv4 only; skips mobile-data/VPN/Wi-Fi Direct interfaces (rmnet, ccmni, tun, ppp, p2p, clat, seth, v4-...); prefers wlan/wifi, then ap/softap, link-local last. |
| TD-11 | ICE servers | None. `iceServers: []`. Host candidates only | Approved (Phase 3) | No STUN/TURN configured anywhere. `PeerConnectionService` creates the peer connection with `iceServers: []`. The local-path check (`PathCheck.fromStats`, fallback `PathCheck.fromCandidates`) ends the call if either address is not private/link-local or no selected pair is found. Phone check that only local candidates are gathered is T-11 (NOT RUN). |
| TD-12 | Media encryption | WebRTC DTLS-SRTP (built in) | Approved (Phase 3) | WebRTC encrypts media with DTLS-SRTP automatically. Signaling itself is still plain WebSocket inside the local network (not encrypted in v1). |
| TD-13 | Android SDK levels | minSdk 24 (Android 7.0), targetSdk 36 (Flutter default), compileSdk 37 | Approved (Phase 0) | flutter_webrtc needs 23+, shared_preferences lists 24+, permission_handler_android 13.1.1 needs compileSdk 37. Installed `platforms;android-37.0` and `build-tools;37.0.0`. targetSdk stays 36, so the Android 17 local-network permission is not triggered. |
| TD-14 | iOS readiness | Keep iOS folder; add Info.plist keys (mic, camera, local network); no iOS build claim | Approved | No Mac available. iOS marked unverified. |
| TD-15 | Git | Not initialized yet | Open | Ask before initializing. |
| TD-16 | Background call, Android | Foreground service with type `microphone`. Ongoing notification "Offline Voice call in progress" with End call action. Permissions: `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_MICROPHONE`, `POST_NOTIFICATIONS` (Android 13+). Start the service only while the app is visible and the mic permission is granted (Android 14+ rule). Wake lock while in call. | Approved (Phase 3) | Implemented in `lib/background/call_background_service.dart` using `flutter_foreground_task` 11.0.3: `startService(serviceTypes: [microphone], notificationTitle, notificationText, notificationButtons: [End call], callback)`, `ForegroundTaskOptions(eventAction: nothing, allowWakeLock: true, allowWifiLock: true, autoRunOnBoot: false, autoRunOnMyPackageReplaced: false, allowAutoRestart: false, stopWithTask: false)`. Notification permission is requested before the service starts. The task handler sends `end_call` to the app, which ends the call and stops the service. `stopWithTask` is false: true stopped the service when the activity paused (screen off / app switch) and ended the call. Fixed 2026-12-24; background call phone check PENDING. |
| TD-17 | Background call, iOS | `UIBackgroundModes` = `audio` in Info.plist. Mic session starts while app is visible. | Approved (kept ready, unverified) | Info.plist key present since Phase 0. The background service code does not run on iOS in v1 (call audio background mode is the iOS mechanism). Unverified until Mac. |
| TD-20 | App name and icon | Rename the app to "VoiceLink" and use the owner's `icon.png` as the launcher icon. | Owner request (2026-12-24) | Display name changed in AndroidManifest (`android:label`), iOS Info.plist (`CFBundleDisplayName`, `CFBundleName`) and all user-visible app text. Package `offline_voice` and app ID `com.offlinevoice.app` are unchanged so updates install over the old app. Icons generated with `flutter_launcher_icons` 0.14.4 from `assets/icon/` (square 1024 px copy of `icon.png`; adaptive icon: background `#E5E4E9`, foreground with 62% safe-zone art). |
| TD-21 | User feedback | In-app "Send feedback" screen (Home button and Settings) with type (Suggestion/Problem/Other), message, optional app and phone info. Send opens the email app with a ready `mailto:` message to `abuan.dev5@gmail.com` (`AppConfig.feedbackEmail`). No server, no account. Uses `url_launcher` 6.3.2. | Owner request (2026-12-24) | Implemented in `lib/screens/home/feedback_screen.dart`, `lib/services/feedback_mail.dart`. Unit test: `test/feedback_mail_test.dart`. Phone test PENDING. Limit: needs an email app on the phone; if none, the screen shows the address. |
| TD-19 | Hotspot phone media | When this phone shares the Wi-Fi hotspot, WebRTC gathers only loopback candidates. Add an app-side UDP relay on that phone (option B). Normal Wi-Fi stays unchanged. | Owner request (2026-12-24) | Implemented in `lib/webrtc/hotspot_relay.dart`; active only when the phone has a hotspot interface and no normal Wi-Fi/Ethernet interface (`detect()` returns null otherwise). Local loopback candidates are sent with the hotspot IP and a relay port; remote candidates are given to the peer connection as `127.0.0.1` relay addresses. UDP and IPv4 only. `PathCheck.isLocalAddress` accepts IPv4 loopback for this relay path. Phone test PENDING. |
| TD-18 | Flutter upgrade | Upgrade Flutter 3.29.2 → current stable before Phase 0 | Approved | Done on 2026-12-22: now Flutter 3.50.4, Dart 3.14.4 (stable, 2026-12-18). A pre-existing untracked build folder in the SDK (`packages/flutter_tools/gradle/bin`) was moved to a temp backup first. Gives newest packages, `flutter_foreground_task` 11, and Swift Package Manager for iOS. |

## Package check notes (2026-12-22)

- `flutter_webrtc` 1.8.0: published ~7 days ago, verified publisher flutter-webrtc.org, MIT.
  Android permissions in its README: CAMERA, RECORD_AUDIO, ACCESS_NETWORK_STATE,
  CHANGE_NETWORK_STATE, MODIFY_AUDIO_SETTINGS. Release builds need ProGuard rules
  from the plugin repository. iOS build workaround (ONLY_ACTIVE_ARCH) is in its README.
- `qr_flutter` 4.1.0: pure Dart, BSD-3.
- `mobile_scanner` 7.5.0: Android/iOS/macOS/web. Needs `NSCameraUsageDescription` on iOS.
  Default (bundled) ML Kit works without internet.
- `permission_handler` 13.1.1: Android/iOS. On iOS with Swift Package Manager it needs
  Flutter 3.44+; on our older Flutter the CocoaPods path applies (for iOS later).
- `shared_preferences` 2.5.6: recommends `SharedPreferencesAsync` / `SharedPreferencesWithCache`.
  Legacy `SharedPreferences` API will be deprecated.

Exact version resolution is confirmed with `flutter pub get` when the project is created.
If a package does not resolve with Dart 3.7.2, report before choosing another version.

## Phase 3 results (2026-12-22)

- WebRTC (`lib/webrtc/peer_connection_service.dart`, verified against flutter_webrtc 1.8.0 /
  webrtc_interface 1.6.0 sources): `createPeerConnection` with `iceServers: []`,
  `sdpSemantics: 'unified-plan'`, `bundlePolicy: 'max-bundle'`, `rtcpMuxPolicy: 'require'`.
  Audio only: `getUserMedia({'audio': {echoCancellation, noiseSuppression, autoGainControl,
  channelCount: 1, sampleRate: 48000}, 'video': false})`. One microphone track added with
  `addTrack`. Offer/answer use only `OfferToReceiveAudio: true`, `OfferToReceiveVideo: false`.
  Bitrate: sender `RTCRtpEncoding.maxBitrate = 32000` via `getParameters`/`setParameters`;
  if the phone rejects it, the default bitrate stays (no failure).
- ICE: local candidates are buffered until the offer/answer is sent
  (`markLocalDescriptionSent`) and remote candidates until the remote description is set, so
  a candidate never arrives before its description. Empty/end-of-candidates lines are dropped.
- Android audio: `Helper.setAndroidAudioConfiguration` (manageAudioFocus, inCommunication,
  voiceCall stream, voiceCommunication/speech attributes); speaker follows the Speaker
  button and the Settings default through `Helper.setSpeakerphoneOn`; reset to off on dispose.
- Path check (`lib/webrtc/path_check.dart`): reads `getStats()`; selected pair comes from a
  `transport` report `selectedCandidatePairId`, else a `candidate-pair` with `nominated` true
  and `state` succeeded (or any succeeded pair). Addresses come from the `candidate` reports
  (`address`, fallback `ip`). Fallback when stats fail: `onSelectedCandidatePairChanged`
  candidate text (address is field 5). Local = private/link-local IPv4 (same rules as the QR
  validation) or link-local/ULA/loopback/IPv4-mapped IPv6. Non-local or unknown after 5 tries
  (300 ms apart) → call ends with "Not a local connection. The call was ended."
- Call flow (`lib/state/call_controller.dart`): host sends offer after `auth_ok`/guest join;
  guest answers; ICE both ways; signaling messages are handled one at a time in order;
  messages that arrive before WebRTC is ready are queued. 15 s connect timeout; `disconnected`
  shows "Reconnecting…" and ends after 10 s; `failed` ends the call. Mute sets
  `track.enabled = false`; Speaker toggles speakerphone. End call sends `bye`, stops the
  background service, stops the mic track, closes the peer connection and closes signaling.
  The host waiting screen and the guest scan screen hand the signaling link to the controller
  and open the call screen; ending the call and tapping Back to Home returns to Home.
- Removed `lib/signaling/phase2_probe.dart`. Both host and guest screens ask for the
  microphone permission (Allow / Open settings) before the call starts.
- Tests: `test/path_check_test.dart` (11 tests) added; `flutter test` 50 passed;
  `flutter analyze` no issues. Phone-to-phone voice test NOT RUN (second phone not with owner yet).
- To verify on phones and record: negotiated audio codec/clock rate/channels, actual AEC/NS/AGC
  in SDP, real bitrate, selected candidate addresses, behavior with screen off/locked and
  End call from the notification.

## Phase 2 results (2026-12-22)

- Local address: `LocalAddressService.findLocalIpv4()` reads `NetworkInterface.list`
  (IPv4, no loopback) and accepts only private/link-local addresses. Mobile-data and VPN
  interfaces are skipped; `wlan*`/`wifi*` interfaces are preferred. No location permission
  needed. If no candidate exists: error "No Wi-Fi connection" with Try again.
- Signaling server: `dart:io` `HttpServer.bind(InternetAddress.anyIPv4, 0)` gives a free
  port; WebSocket upgrade on `/`. First frame must be `auth` within 5 s; one guest at a
  time; wrong session ID or token -> `error` `invalid_token` then close; second guest ->
  `error` `busy` then close; first frame not `auth` -> `auth_required`; bad/oversized frame
  -> `bad_message`; wrong protocol version -> `version`. `bye` from guest closes the guest
  connection. `close()` sends `bye`, closes the socket and server, and discards the
  session/token.
- Signaling client: connects with a 10 s timeout, sends `auth` (with device name), waits
  for `auth_ok` (or an `error` mapped to plain text: busy, invalid_token, version) and then
  emits later messages on a stream. Connection end -> `SignalingClientClosed`.
- Protocol (`lib/signaling/protocol.dart`): sealed message classes; JSON text frames;
  limits 4 KB for control messages and 64 KB for offer/answer (checked in UTF-8 bytes);
  offer/answer use the nested `{type, sdp}` description object.
- QR payload: `{"v":1,"ip":...,"port":...,"sid":...,"tok":...}` (~100 chars).
  Validation: version 1, private/link-local IPv4, port 1024–65535, 8-char `A-Z0-9` session ID,
  32 lowercase hex token. Invalid values and non-JSON are rejected.
- Guest camera: `mobile_scanner` 7.5.1 with QR format only; `permission_handler` asks for
  camera before the scanner is shown; denied screen has "Allow camera" or "Open settings";
  torch button enabled only when the torch is available; only valid Offline Voice QR codes
  trigger a connection.
- Temporary: `Phase2Probe` sends a dummy offer after `auth_ok` and the guest answers it,
  so the "Signaling connected / offer and answer exchanged" state can be tested on 2 phones
  before WebRTC exists. Phase 3 removes it.
- Tests: `flutter test` 39 passed (see TESTING_REPORT.md). Phone-to-phone Wi-Fi test NOT RUN.
- Known limitation to verify on phones: interface names differ by phone brand; the
  `wlan`/`ap` preference is a heuristic. If a phone picks no address or the wrong one,
  the candidate list order can be adjusted in `LocalAddressService`.

## Phase 0 results (2026-12-22)

Resolved with Flutter 3.50.4 / Dart 3.14.4 (`flutter pub get`):

| Package | Resolved |
|---|---|
| `flutter_webrtc` | 1.8.0 |
| `dart_webrtc` | 1.9.1 |
| `qr_flutter` | 4.1.0 |
| `mobile_scanner` | 7.5.1 |
| `permission_handler` | 13.1.1 |
| `shared_preferences` | 2.5.6 |
| `flutter_foreground_task` | 11.0.3 |
| `material_ui` | 1.14.0 (new Flutter template default UI package) |

- Android toolchain from the Flutter 3.50 template: AGP 9.3.1, Kotlin 2.4.20, Gradle 9.5.0.
- `qr` 3.0.3 is the newest version allowed by `qr_flutter` 4.1.0 (qr 4.0.1 exists but is outside its constraint).
- iOS bundle ID set to `com.offlinevoice.app` in `ios/Runner.xcodeproj/project.pbxproj`.
- `mobile_scanner` / `permission_handler` are Android-only in use here; iOS stays kept ready.

### Build errors found and fixed

1. First debug build failed in `:mobile_scanner:compileDebugKotlin` with a file-lock error
   ("Could not delete ... caches-jvm"). Cause: a previous build was cut off at the tool time limit
   and left Gradle state. Fixed by stopping Gradle daemons and a clean build folder.
2. `permission_handler_android` warned it needs compileSdk 37. Fixed: installed platform 37.0 and
   build-tools 37.0.0, set `compileSdk = 37` in `android/app/build.gradle.kts`.

### Current warnings (not errors)

- flutter_webrtc 1.8.0 applies the Kotlin Gradle Plugin; Flutter 3.50 prints a warning that
  future Flutter versions may fail to build plugins that do this. Builds succeed today.
- The flutter_webrtc project compiles its Java sources against a Kotlin class; the clean build passed.

## Additional checks (2026-12-22, background call)

- Android docs: a foreground service of type `microphone` is required to keep the mic
  in the background; it must be started while the app is in the foreground.
- `flutter_foreground_task` 11.0.3: Flutter 3.44.0+, Dart 3.12.0+, minSdk 21.
  Not compatible with Flutter 3.29.2. Kotlin 2.2.20+ and Gradle 8.11.1+ needed.
- Flutter updated to 3.50.4 (Dart 3.14.4), stable, released 2026-12-18.
- flutter doctor after upgrade: Android licenses not accepted yet; two adb binaries
  found (C:\Android\platform-tools\adb.exe and C:\scrcpy\adb.exe) — may affect device detection.
