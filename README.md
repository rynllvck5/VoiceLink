# VoiceLink

VoiceLink makes voice calls between two Android phones on the same local Wi-Fi network or
hotspot. It needs no internet connection and no server.

## Features

- Full-duplex voice call over the local network (WebRTC, Opus mono 48 kHz, capped at 32 kbps).
- QR code pairing. No account, no sign-in, no cloud.
- Works on a shared Wi-Fi network and when one phone shares its hotspot.
- Call continues with the screen off or when the app is in the background (Android foreground
  service with an ongoing notification and an "End call" button).
- Mute, speakerphone and call timer.
- In-app feedback form (opens your email app).

## Download

Get the latest APK from the **Releases** page:
<https://github.com/rynllvck5/VoiceLink/releases>

1. Download `app-release.apk` on the phone.
2. Open the file and allow "Install unknown apps" for your file manager or browser if Android
   asks for it.
3. Install and open VoiceLink.

To update, install a newer APK over the old one. Your settings stay.

## How to use

1. Put both phones on the same Wi-Fi network, or turn on the hotspot of one phone and connect
   the other phone to it.
2. On one phone, tap **Create Connection** and allow microphone access. A QR code is shown.
3. On the other phone, tap **Join Connection**, allow camera and microphone access, and scan
   the QR code.
4. The call starts. Keep both phones close. Tap **End call** on the screen or in the
   notification to stop.

## Requirements

- Android 7.0 (API 24) or newer.
- Microphone on both phones. Camera on the phone that scans the QR code.
- Both phones on the same Wi-Fi or hotspot. The internet is not used.

## Build from source

You need Flutter (stable, Dart 3.14 or newer) and the Android SDK.

```bash
flutter pub get
flutter build apk --release
```

The APK is written to `build/app/outputs/flutter-apk/app-release.apk`.

Release signing: create `android/key.properties` with your keystore details (do not commit it;
it is in `.gitignore`):

```properties
storePassword=...
keyPassword=...
keyAlias=voicelink
storeFile=voice-link-release.jks
```

Put the keystore file in `android/app/`. If `android/key.properties` is missing, the release
build falls back to the debug key. Keep the keystore and its passwords in a safe place: every
future update must be signed with the same key.

## Publish a new release on GitHub

1. Change the version in `pubspec.yaml` (for example `1.0.1+2` to `1.0.2+3`; the number after
   `+` must go up for every release).
2. Build the APK: `flutter build apk --release`.
3. Commit and push the code change:
   `git add -A && git commit -m "Version 1.0.2" && git push`.
4. On GitHub, open the repository, click **Releases** -> **Draft a new release**.
5. Click **Choose a tag**, type `v1.0.2`, and choose **Create new tag on publish**.
6. Set the title (for example `VoiceLink 1.0.2`) and write short release notes.
7. Attach `build/app/outputs/flutter-apk/app-release.apk` (drag the file into the release box).
8. Click **Publish release**.

## Project docs

- `ARCHITECTURE.md` — how the app is built.
- `TECHNICAL_DECISIONS.md` — technical choices and why.
- `CHANGELOG.md` — changes per version.
- `KNOWN_ISSUES.md` — limits and test results.
- `TESTING_REPORT.md` — tests that were run.
- `DEVELOPMENT_PLAN.md` — phases and status.

## Feedback

Use **Send feedback** in the app, or write to <abuan.dev5@gmail.com>.

## Status

- Android: works on two phones over the same Wi-Fi and over a hotspot (tested on TECNO CL7).
- iOS: project files exist but the app is not built or tested (needs a Mac with Xcode).
