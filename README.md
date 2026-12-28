# VoiceLink

VoiceLink makes voice calls between two phones on the same Wi-Fi network or hotspot.
It needs no internet connection and no server. VoiceLink is for Android only for now.

An iPhone version is not available yet. Apple needs a paid Apple Developer account
(99 USD per year) to sign an iPhone app. The iPhone code is kept in the project, but no
iPhone file is published for now.

## Features

- Full-duplex voice call over the local network.
- Works on a shared Wi-Fi network and when one phone shares its hotspot.
- The call continues when the screen is off or the app is in the background. An ongoing
  notification has an **End call** button.
- Audio output button: **Speaker** (loudspeaker), **Phone** (earpiece) or **Headset**.
  With a wired or Bluetooth headset connected, tap it to pick another output. Without a
  headset, tap it to switch between the loudspeaker and the earpiece.
- Mute and call timer.
- QR code pairing. No account, no sign-in, no cloud.
- **How to use** button with steps for hotspot and same Wi-Fi.
- Mandatory update notice when a newer version is on the Releases page.
- What's New bell on the Home screen with the release notes of the installed version.
- Share Music keys are revalidated about every 7 days. Open the app with internet at
  least once a month. Keys from phones that stopped using the app are freed after 30 days.
- No call is recorded.

## Download

Get the latest APK from the **Releases** page:
<https://github.com/rynllvck5/VoiceLink/releases/latest>

The file has the app name and version: `VoiceLink-<version>.apk`, for example
`VoiceLink-1.0.4.apk`.

Install the same version on both phones.

### How to install on Android

1. Tap the APK file on the Releases page to download it on the phone.
2. Open the downloaded file. Check **Downloads** or the notification bar.
3. If Android says the file cannot be installed from this source, tap **Settings** and turn
   on **Allow from this source** (or **Install unknown apps**) for your browser or file
   manager. Then tap **Back** and **Install**.
4. Google Play Protect may show **"Unsafe app blocked"** or say the app was not checked.
   Tap **More details**, then tap **Install anyway**. This is normal and safe for VoiceLink:
   the app is not from the Play Store, and it has no ads, no tracking, and no internet
   servers. The app only uses the local Wi-Fi or hotspot.
5. Tap **Install**, then **Open**.

To update, download the newer APK, install it over the old app, and keep your settings.
Or open VoiceLink: when a new version is on GitHub, an **Update Required** pop-up
appears with an **Update Now** button that opens the latest release. The pop-up
cannot be closed until the app is updated.

## How to use

1. Put both phones on the same Wi-Fi network, or turn on the hotspot of one phone and connect
   the other phone to it.
2. On one phone, tap **Create Connection** and allow microphone access. A QR code is shown.
   The QR code screen has a **How to use** button with the full steps for hotspot and same
   Wi-Fi.
3. On the other phone, tap **Join Connection**, allow camera and microphone access, and scan
   the QR code.
4. The call starts. Keep both phones close. Tap **End call** on the screen or in the
   notification to stop.

## Requirements

- Android 7.0 (API 24) or newer.
- Microphone on both phones. Camera on the phone that scans the QR code.
- Both phones on the same Wi-Fi or hotspot. The internet is not used.

## Notes

- Some Wi-Fi routers block phone-to-phone traffic (client isolation). If the call does not
  connect on Wi-Fi, use a phone hotspot instead.
- To use Bluetooth earphones or a headset, connect them before or during the call. The
  audio button shows **Headset**. Tap it to choose the loudspeaker, phone or headset.

## Feedback

Use **Send feedback** in the app, or write to <abuan.dev5@gmail.com>.
