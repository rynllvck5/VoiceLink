# VoiceLink

VoiceLink makes voice calls between two phones on the same Wi-Fi network or hotspot.
It needs no internet connection and no server. The main app is for Android. An unsigned iOS
build is also available.

## Features

- Full-duplex voice call over the local network.
- Works on a shared Wi-Fi network and when one phone shares its hotspot.
- The call continues when the screen is off or the app is in the background. An ongoing
  notification has an **End call** button.
- Speaker button: **on** uses the loudspeaker. **off** uses the earpiece, a connected wired
  headset, or connected Bluetooth earphones (like a normal phone call).
- Mute and call timer.
- QR code pairing. No account, no sign-in, no cloud.
- **How to use** button with steps for hotspot and same Wi-Fi.
- Shows a notice when a newer version is on the Releases page.
- No call is recorded.

## Download

Get the latest files from the **Releases** page:
<https://github.com/rynllvck5/VoiceLink/releases/latest>

The files have the app name and version:
- Android: `VoiceLink-<version>.apk`, for example `VoiceLink-1.0.4.apk`.
- iPhone: `VoiceLink-<version>-unsigned.ipa`, for example
  `VoiceLink-1.0.4-unsigned.ipa`.

Install the same version on both phones.

### How to install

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
Or open VoiceLink: when a new version is on GitHub, a notice appears on the Home screen
with an **Update** button that opens the latest release.

### How to install on iPhone (free, no Mac needed)

Codemagic builds the iOS app on a Mac mini M2 runner and puts the unsigned IPA file on the
Releases page. The free plan gives 250 Mac build minutes each month, and a build starts
when a version tag (for example `v1.0.4`) is pushed. It needs no Apple Developer account to
build. An iPhone cannot install an unsigned app as it is, so sign it with a free Apple ID:

1. On the iPhone, turn on **Developer Mode**: **Settings > Privacy & Security > Developer
   Mode**.
2. On a Windows computer, install **Sideloadly** from <https://sideloadly.io> and install
   **Apple Devices** from the Microsoft Store.
3. Connect the iPhone to the computer. Open Sideloadly.
4. Drag `VoiceLink-<version>-unsigned.ipa` into Sideloadly. Type your Apple ID. Tap **Start**.
5. Enter your Apple ID password and the code if the iPhone asks.
6. On the iPhone, open **Settings > General > VPN & Device Management**, trust your Apple ID,
   then open VoiceLink.

A free Apple ID signs the app for **7 days**. After 7 days, run Sideloadly again to install it
again. A paid Apple Developer account is not needed.

The iOS build is new and is not tested on a real iPhone yet. Please send feedback if you find
a problem.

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

- Android 7.0 (API 24) or newer. iPhone with iOS 15 or newer.
- Microphone on both phones. Camera on the phone that scans the QR code.
- Both phones on the same Wi-Fi or hotspot. The internet is not used.

## Notes

- Some Wi-Fi routers block phone-to-phone traffic (client isolation). If the call does not
  connect on Wi-Fi, use a phone hotspot instead.
- To use Bluetooth earphones, connect them before or during the call. Turn the speaker button
  off to hear the call in the earphones.
- The iOS build comes from Codemagic as an unsigned IPA and is not tested on a real
  iPhone yet. Use a free Apple ID with Sideloadly to install it.

## Feedback

Use **Send feedback** in the app, or write to <abuan.dev5@gmail.com>.
