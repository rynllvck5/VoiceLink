# Offline Voice — Known Issues and Limitations

Last update: 2026-12-24

## Environment limitations

- iOS: not buildable on the current Windows PC. Needs a Mac with Xcode.
  iOS is "kept ready, not built, not tested".
- iOS local network permission (iOS 14+): user must allow "Local network" on the phone
  that connects to the other device. The host phone only listens (not gated by iOS),
  but WebRTC media may still trigger the prompt. To verify on an iPhone.
- Android hotspot and iPhone Personal Hotspot cannot be controlled by an app.
  The user turns them on manually.
- Router scenario: "client isolation" on some routers blocks phone-to-phone traffic.
- Emulators cannot verify hotspot or WebRTC local-network behavior.

## Software version notes

- Flutter was upgraded to 3.50.4 (Dart 3.14.4) on 2026-12-22. Swift Package Manager is
  available for iOS, which current flutter_webrtc needs for its newest iOS WebRTC build.
- Android licenses accepted on 2026-12-22. Android SDK platform 37.0 and build-tools 37.0.0 installed.
- Two adb binaries exist (C:\Android\platform-tools and C:\scrcpy); may cause device
  detection conflicts. Owner decision if the PATH needs a change.
- Flutter 3.50 warning: flutter_webrtc 1.8.0 applies the Kotlin Gradle Plugin, and future
  Flutter versions may fail to build such plugins. Not an error today.
- Debug APK is large (debug build, includes all phone CPU types). Release APK will be smaller.
- Flutter upgrade moved a pre-existing SDK build folder to a temp backup:
  %TEMP%\flutter_gradle_bin_backup_20261222 (not part of the app).
- flutter_webrtc ProGuard rules are applied in `android/app/proguard-rules.pro`. The upstream
  file has one broken comment line; our copy fixes it.
- mobile_scanner default bundled ML Kit adds about 3–10 MB to the app.
  Unbundled model would need a download → not used (offline requirement).

## Phone test result: 2026-12-24 (2 phones on the same Wi-Fi network: WORKS)

- Setup: both TECNO CL7 phones connected to the same Wi-Fi network (`192.168.100.x`).
  The host QR showed `192.168.100.5:...`.
- Result: the call connected. Mute, speaker and End call worked on the phones.
- Bug found and fixed: after the call ended, "Back to Home" showed a black screen. Cause:
  the call screen closed itself to Home while the screen below it (waiting or scanner) also
  closed itself, so the Home screen was removed too. `CallScreen._goHome` now closes only the
  call screen; the screen that opened the call closes itself and returns to Home. Fix installed on
  both phones; phone re-check pending.
- Covered: a phone that shares its hotspot cannot use WebRTC media (see finding 2).
  Use a common Wi-Fi network (router or a third phone's hotspot) instead.

## Phone test finding 2: 2026-12-24 (hotspot phone has no media network)

- Setup seen in the phone state: phone 1 shares its Wi-Fi hotspot
  (interface `ap0`, address `10.148.146.14/24`). Phone 2 is connected to that
  hotspot as a Wi-Fi client (interface `wlan0`, address `10.148.146.26`).
- WebRTC on the hotspot-sharing phone finds 0 networks (`Android network monitor found 0
  networks`) and gathers only loopback candidates (`127.0.0.1`, `::1`). Sending to another phone
  from those sockets fails (`UDP send ... failed with error 22`).
- The Wi-Fi client phone gathers its `wlan0` candidate correctly, and the SDP offer/answer is now
  correct (1 audio m-line each). The call fails only because the hotspot phone cannot send or
  receive media over `ap0`.
- This is a known WebRTC-on-Android limit: tethering interfaces (hotspot, USB, Bluetooth) are not
  in the Android network list that WebRTC uses for ICE candidates.
- Not an app permission problem: INTERNET, ACCESS_NETWORK_STATE, CHANGE_NETWORK_STATE,
  ACCESS_WIFI_STATE are all in the manifest.
- With both phones on the same Wi-Fi network the call connected (see result above).
- Chosen: option B (app-side UDP relay) added on 2026-12-24 in `lib/webrtc/hotspot_relay.dart`.
  It is used only when this phone has a hotspot interface and no normal Wi-Fi/Ethernet interface;
  all other phones use the old path. Hotspot call test on the two phones: PASS (owner confirmed,
  both hotspot roles, 2026-12-24).
  Limit: the relay carries UDP candidates only (no TCP) and supports IPv4 only.

## Phone test finding: 2026-12-24 (first real 2-phone call attempt)

- Result: FAIL. The call did not connect on the first 2-phone try (phone 1: TECNO CL7; phone 2:
  the owner's second Android phone).
- Seen on phone 2 (scanner): the scan screen closed with "Not connected" / "The other phone ended
  the session" soon after the QR scan.
- Seen on phone 1 (host, QR): call screen opened, then "Call ended" and "Could not set up the call.
  Try again." with the timer at 00:00.
- Reason from the phone 1 logcat: the host rejected the guest's answer SDP:
  `Failed to set remote answer sdp: The order of m-lines in answer doesn't match order in offer.
  Rejecting answer.` The host code path (`CallController._enqueue` catch) then ended the call and
  sent `bye`, which gave the messages on both phones.
- The same negotiation sequence (host sends offer, guest answers) succeeds in an on-phone
  integration check with both peer connections in one process (offer and answer both have one
  `m=audio` line, connection reaches `connected`). The cause of the mismatch between the 2 phones
  is not found yet.
- Next step: debug-only logs `[OV] ... m-lines ...` were added to `PeerConnectionService`
  (offer/answer m-lines and the rejected answer). The diagnostic debug APK is built but NOT
  installed: the phone was disconnected from USB. Connect the phone, install the APK, repeat the
  call, and read the `[OV]` lines in `adb logcat`.

## Phase 3 notes (current state)

- Phase 3 is built, checked by tests and tested on 2 phones: the call connected on the same
  Wi-Fi and with both hotspot roles (owner confirmed, 2026-12-24).
- The Phase 3 debug APK was built (245 MB) and installed on phone 1: NOT confirmed. The adb
  install attempts timed out (phone locked or USB busy). Unlock phone 1, check the USB cable,
  then install again from the project folder:
  `C:\Android\platform-tools\adb.exe install -r "build\app\outputs\flutter-apk\app-debug.apk"`
- Phase 2 phone checks (QR scan, camera, torch, wrong QR, busy host, no Wi-Fi) are also still
  NOT RUN because the second phone is not with the owner yet. Phase 3 changed the same screens
  (microphone permission step added; connected stage replaced by the call screen).
- The dummy Phase 2 offer/answer (`phase2_probe.dart`) is removed. The real WebRTC call is wired.
- The call screen (`CallScreen`, `CallController`) is now the real call: status, timer, local
  connection addresses, mute, speaker, End call, ended reason.
- Audio values (codec, 48 kHz mono, AEC/NS/AGC) are REQUESTED in code. The values actually
  negotiated are in the SDP and have not been read on a phone yet.
- Bitrate: sender `maxBitrate` is set to 32000 bps. If the phone rejects the change, WebRTC
  keeps its default bitrate and the call continues (not reported to the user).
- Local-path check: uses WebRTC stats first, then the selected candidate pair event. A public
  address or no pair after 5 tries ends the call with "Not a local connection. The call was
  ended." Not yet observed on a phone.
- Background call: foreground service (type `microphone`) starts when the call screen opens.
  Notification permission is requested at that moment (Android 13+). If the user refuses
  notifications, the service still runs without a visible notification. Not tested on a phone.
- Some phone brands (Xiaomi, Huawei, Samsung power saving) may stop background work unless
  battery restrictions are disabled for the app. No Settings help note yet.
- Android audio routing uses communication mode + voice call stream. Real speaker/mute
  behavior and echo cancellation need the phone test.
- iOS: background service code is Android-oriented; iOS keeps the `audio` background mode from
  Phase 0. iOS is not built or tested.

## Phase 2 notes

- After sign-in, host and guest exchanged a TEMPORARY dummy offer/answer
  (`lib/signaling/phase2_probe.dart`). Removed in Phase 3; replaced by the real WebRTC exchange.
- Host address selection is a heuristic: private IPv4 only, mobile-data/VPN interfaces
  skipped, `wlan`/`wifi` names preferred, then `ap`/`softap`, link-local last. Interface
  names differ by phone brand. If the host shows no address or the wrong one (for example
  on a hotspot with an unusual interface name), adjust `LocalAddressService`.
- Host waits for a guest for the whole time the screen is open. There is no session expiry
  timer yet. "Cancel"/"End session" closes the server and discards the token.
- If a guest disconnects before the call, the host goes back to the waiting QR screen and
  tells the user "The other phone disconnected." Same session/token stays valid until the
  host ends the session. The 60 s rejoin window (D-14 follow-up) is decided in Phase 4.
- Host shows a SnackBar when a wrong or old QR code (wrong token) is refused.
- The guest scanner only accepts valid Offline Voice QR codes. Other QR codes are ignored
  without a message.
- Guest camera lifecycle: the scanner stops when the app goes to the background and starts
  again on return. Torch state is not kept across that.
- Signaling is plain WebSocket inside the local network (not encrypted). Media will use
  DTLS-SRTP in Phase 3. Documented limitation from the architecture.
- No automatic discovery (mDNS) in v1: the guest must scan the QR code.

## Phase 1 notes (done, reviewed on phone)

- Owner installed the Phase 1 debug APK and approved it: "Phase 1 looks good on my phone."
- The two "Preview call screen (demo)" links were removed in Phase 2.

## Known design limitations (v1)

- Signaling messages are not encrypted (local network only). Media is encrypted (DTLS-SRTP).
- One guest per host session.
- Background call (v1): Android shows a permanent call notification and keeps a foreground
  service, wake lock and Wi-Fi lock. Some phone brands may still stop background apps unless
  battery restrictions are disabled for the app. A fully powered-off phone always ends the call.
- No automatic discovery (mDNS) in v1.
- Interface language: English only in v1.

## Not yet verified (must be tested on real phones)

- [ ] Phase 2: Host phone shows real QR + address; guest scans it and connects
      (the connected stage now opens the call screen directly)
- [ ] Phase 2: Camera permission dialog, denied screen, torch button
- [ ] Phase 2/3: No Wi-Fi error on the host screen (Wi-Fi and hotspot off)
- [ ] Phase 2: Wrong or old QR code refused (host shows SnackBar; guest shows message),
      second guest sees "Host is busy"
- [ ] Phase 3: Microphone permission prompt on host and guest; denied screens and Open settings
- [x] Hotspot host (either phone) ↔ guest connection (PASS, 2026-12-24)
- [ ] Router connection with internet disabled
- [ ] Two-way audio at the same time
- [ ] Selected ICE path is local only (the call screen shows the two local addresses)
- [ ] Mute, speaker, end call, timer
- [ ] Unexpected disconnect and reconnect ("Reconnecting…", then ended after 10 s)
- [ ] Call continues with screen off / phone locked / app in background
- [ ] Call can be ended from the Android notification
- [ ] Negotiated SDP audio values to record after the first call

## Phone test finding: 2026-12-24 (call ended in the background)

- Owner report: when one phone turns off the screen, goes to another app, or the app is in the
  background, the call ends after a few seconds.
- Cause: the background service was started with `stopWithTask: true` in
  `lib/background/call_background_service.dart`. In `flutter_foreground_task` 11.0.3 this option
  installs a visibility tracker that stops the foreground service as soon as the activity is
  paused (screen off or app switch). Without the service the process is frozen in the background
  and the call drops.
- Fix: `stopWithTask: false` in the service options and `android:stopWithTask="false"` on the
  service in `AndroidManifest.xml`. The service now stays alive, with the wake lock and Wi-Fi lock,
  until the call ends or "End call" is tapped in the notification.
- Also removed the Home status card ("Not connected / Ready when both phones share a network.")
  because it never changed and had no function.
- Phone check of the background call (T-19) is PENDING.
