# Offline Voice — Project Requirements

Status: living document. Only approved items are listed as "Approved".
Last update: 2026-12-22

## 1. Product summary

Offline Voice is a mobile app that lets two phones make a real-time voice call
on a local Wi-Fi network with no internet connection.

- Works on: Android and iOS (same code base).
- Roles: one device is the Host (creates the session), the other is the Guest (joins it).
- No server, no cloud, no online account, no STUN/TURN relay.

## 2. Approved decisions

| ID | Decision | Status | Date |
|---|---|---|---|
| D-01 | Framework: Flutter, language: Dart | Approved | 2026-12-22 |
| D-02 | Real-time audio: WebRTC through `flutter_webrtc` | Approved | 2026-12-22 |
| D-03 | Audio codec: Opus, mono, 48 kHz target, 24–32 kbps target bitrate | Approved | 2026-12-22 |
| D-04 | Full-duplex voice. No video, no recording, no messaging | Approved | 2026-12-22 |
| D-05 | First pairing method: QR code. No automatic discovery in v1 | Approved | 2026-12-22 |
| D-06 | Local signaling in the app (one device hosts it, the other connects) | Approved | 2026-12-22 |
| D-07 | Local-only WebRTC: no STUN, no TURN, no internet relay | Approved | 2026-12-22 |
| D-08 | Hotspots are turned on manually in system settings. App shows instructions | Approved | 2026-12-22 |
| D-09 | No backend, no cloud services, no internet dependency | Approved | 2026-12-22 |
| D-10 | App display name: VoiceLink (renamed from Offline Voice on 2026-12-24 by owner request; app ID stays `com.offlinevoice.app`) | Approved | 2026-12-24 |
| D-11 | Platform scope: Android first. iOS code stays ready, but is not built/tested until a Mac is available | Approved | 2026-12-22 |
| D-12 | Distribution: personal use on owner's phones (APK install). Not Google Play | Approved | 2026-12-22 |
| D-13 | App ID (applicationId / bundle ID): `com.offlinevoice.app` | Approved | 2026-12-22 |
| D-14 | Background call in v1: the call continues when the screen is off, the phone is locked, or another app is open (Android permanent call notification with End call; iOS audio background mode) | Approved | 2026-12-22 |

## 3. Environment (verified on 2026-12-22)

- Windows 11 laptop, Java 17. Flutter was 3.29.2 at inspection; upgraded to 3.50.4 (Dart 3.14.4).
- Android SDK 36, platforms 33–36, build-tools 34–36, NDK 27.x, adb 36.
- No macOS / Xcode → iOS cannot be built or signed here.
- Test phones: 2 Android phones (owner). No iPhone available now.
- Flutter upgraded on 2026-12-22 (approved): now Flutter 3.50.4, Dart 3.14.4.
- No physical device connected at inspection time.

## 4. Functional requirements (v1, must have)

1. Home screen: app name and logo, Create Connection, Join Connection, Settings, connection status.
2. Host flow: start local signaling, show QR code, show session ID, show waiting status,
   show instructions for the other user, Cancel button.
3. Guest flow: open QR scanner, scan host QR, connect to host signaling, complete setup.
4. Local signaling: exchange session info, SDP offer/answer, ICE candidates, session token,
   connection status. Local network only.
5. Voice call: full-duplex audio, microphone input, speaker output, low latency.
   Echo cancellation, noise suppression, automatic gain control where supported.
6. Call screen: connection status, connected device info, call duration, mute/unmute,
   speaker control, end call.
7. Handle unexpected disconnection. Allow reconnect.
8. Microphone and camera runtime permissions, with clear messages if denied.
9. Session token is random per session and is invalid after the session ends.
10. Reject unauthorized or invalid connection attempts.
11. Selected network path is checked: if it is not a local address, the call ends.
12. Works when the internet is unavailable.
13. Call continues in the background: screen off, phone locked, or another app open.
    Android shows a permanent "Call in progress" notification with an End call action.
14. A fully powered-off phone ends the call (no app can avoid this).

## 5. Out of scope for v1 (future, needs approval)

- Automatic device discovery (mDNS/Bonjour).
- Video, recording, messaging.
- Advanced reconnect logic, network diagnostics, audio tuning UI.
- Play Store / App Store publishing.
- iOS build (until a Mac is available).

## 6. Hard limitations (known at requirement time)

- App cannot turn hotspots on or off by itself (OS restriction).
- iOS outgoing local connections need the user to allow "Local network" (iOS 14+).
- On an existing router, phone-to-phone traffic can be blocked by "client isolation".
- iPhone builds need a Mac with Xcode. Android builds need USB debugging on the phones.
- Emulators cannot prove hotspot behavior. Real phones are required.

## 7. Open questions

- None blocking. UI design details will be proposed in Phase 1 for approval.
