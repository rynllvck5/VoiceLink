# Offline Voice — Testing Report

Only tests that were actually executed are listed here. All other items are NOT RUN.

Environment: Windows 11, Flutter 3.50.4, Dart 3.14.4, Android SDK platform 37.0, build-tools 37.0.0.
Test phones: 2 TECNO CL7 Android phones (owner).

| ID | Phase | Test | Method | Result | Date | Notes |
|---|---|---|---|---|---|---|
| T-01 | 0 | `flutter analyze` passes | command | PASS | 2026-12-22 | No issues (also after Phase 1, Phase 2 and Phase 3). |
| T-02 | 0 | Debug APK builds | command | PASS | 2026-12-22 | Phase 0: 208 MB. Phase 1: 234 MB. Phase 2: 245 MB. Phase 3: 245 MB (245,440,440 bytes). |
| T-03 | 1 | Smoke widget test (Home shows main actions) | `flutter test` | PASS | 2026-12-22 | 1 test passed. |
| T-04 | 1 | Screens show and navigate on a phone | phone, manual | PASS | 2026-12-22 | Owner installed the debug APK and reviewed all screens: "Phase 1 looks good on my phone." |
| T-04a | 2 | Hotspot: host + guest reach "Signaling connected" and exchange dummy offer/answer | 2 phones | NOT RUN | | Needs 2 phones on one Wi-Fi/hotspot. |
| T-04b | 2 | Scanner: camera preview, QR scan, torch button, camera permission prompt | phone | NOT RUN | | |
| T-04c | 2 | Host: real QR shown, no-Wi-Fi error and Try again | phone | NOT RUN | | Test no-Wi-Fi with Wi-Fi and hotspot off. |
| T-05 | 2 | Wrong token rejected | unit test | PASS (unit) | 2026-12-22 | `signaling_test.dart`: wrong token and wrong session ID are refused with `invalid_token`; host shows no guest. Phone test NOT RUN. |
| T-06 | 2 | Second guest rejected as busy | unit test | PASS (unit) | 2026-12-22 | `signaling_test.dart`: second guest gets `busy` while the first stays connected. Phone test NOT RUN. |
| T-06a | 2 | Protocol encode/decode and size limits | unit test | PASS | 2026-12-22 | `protocol_test.dart`: all 7 message types, bad JSON, wrong types, wrong version, 4 KB and 64 KB limits. |
| T-06b | 2 | QR payload validation | unit test | PASS | 2026-12-22 | `session_info_test.dart`: round trip, field names, private-IP rules, bad version/IP/port/session ID/token. |
| T-06c | 2 | Host sign-in timeout, non-auth first message, malformed message, host close, unreachable host | unit test | PASS | 2026-12-22 | `signaling_test.dart` on loopback sockets. |
| T-07 | 3 | Voice call, both directions, simultaneous | 2 phones | PASS | 2026-12-24 | Owner confirmed the call works on the two phones (same Wi-Fi and hotspot). |
| T-08 | 3 | Call with internet disabled | 2 phones | NOT RUN | | |
| T-09 | 3 | Both hotspot roles (phone 1, then phone 2) | 2 phones | PASS | 2026-12-24 | Owner confirmed: "Everything works perfectly fine now." |
| T-10 | 3 | Existing router, internet off | 2 phones | NOT RUN | | |
| T-11 | 3 | Selected ICE path is local only | logs | NOT RUN | | Unit part (`PathCheck`) PASS; phone check pending. |
| T-12 | 3 | Mute, speaker, end call, timer | 2 phones | PASS | 2026-12-24 | Owner confirmed on the two phones. |
| T-13 | 4 | Unexpected disconnect + reconnect | 2 phones | NOT RUN | | |
| T-14 | 4 | Permission denied message | phone | NOT RUN | | Applies to camera, microphone and notification permission. |
| T-15 | 4 | No Wi-Fi message | phone | NOT RUN | | |
| T-16 | 5 | Release APK install and call | 2 phones | NOT RUN | | |
| T-17 | 5 | iOS build and call | Mac + iPhone | BLOCKED (no Mac) | | |
| T-18 | 3 | Selected-pair stats parsing and address checks | unit test | PASS (unit) | 2026-12-22 | `path_check_test.dart`: 11 tests-part of the 50: nominated pair, transport-selected pair, `ip` fallback, public address rejected, missing data returns null, candidate text parsing, IPv4/IPv6 local-address rules. Phone test T-11 NOT RUN. |
| T-19 | 3 | Call continues with screen off / locked / other app; End call from notification | 2 phones | NOT RUN | | Failed on 2026-12-24 (call ended in background). Cause found: `stopWithTask: true` stopped the service on activity pause. Fixed; waiting for phone re-check. |

## Phase 3 automatic checks (2026-12-22)

- `flutter analyze`: No issues found.
- `flutter test`: 50 tests passed (protocol, session_info, signaling, path_check, widget).
- `path_check_test.dart` covers only the pure address/stats logic. It does not prove WebRTC,
  audio, microphone permission, the foreground service or the notification. Those need the
  2-phone test.

## Phase 2 automatic checks (2026-12-22)

- `flutter analyze`: No issues found.
- `flutter test`: 39 tests passed (protocol_test.dart, session_info_test.dart,
  signaling_test.dart, widget_test.dart).
- Note: the signaling unit tests use real loopback sockets on the PC. They do not
  prove phone-to-phone behavior over Wi-Fi. That proof is the 2-phone test (T-04a).
