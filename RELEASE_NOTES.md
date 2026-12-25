# VoiceLink 1.0.4

### What is new in 1.0.4

- The Home screen is cleaner. **How to use**, **Settings** and **Send feedback** now sit in one
  row of small text buttons at the bottom.
- First iOS build: `VoiceLink-1.0.4-unsigned.ipa`. It is built by GitHub Actions. It is not
  tested on an iPhone yet.

### Download

- Android: **`VoiceLink-1.0.4.apk`**
- iPhone: **`VoiceLink-1.0.4-unsigned.ipa`** (needs a free Apple ID to sign it, see below)

Install the same version on both phones.

### How to install on Android

1. Tap `VoiceLink-1.0.4.apk` to download it.
2. Open the downloaded file. Check **Downloads** or the notification bar.
3. If Android asks, allow **Install unknown apps** (or **Allow from this source**) for your
   browser or file manager.
4. If Play Protect shows **"Unsafe app blocked"** or says the app was not checked, tap
   **More details**, then **Install anyway**. This is normal: VoiceLink is not from the Play
   Store. The app is safe, has no ads, no tracking, and no internet servers. It only talks to
   the other phone on your Wi-Fi or hotspot.
5. Tap **Install**, then **Open**.

### How to install on iPhone (free, no Mac needed)

The IPA file is not signed. An iPhone cannot install it as it is. Sign it with a free Apple ID
on a Windows computer:

1. On the iPhone, turn on **Developer Mode**: **Settings > Privacy & Security > Developer Mode**.
2. On the Windows computer, install **Sideloadly** from <https://sideloadly.io> and install
   **Apple Devices** from the Microsoft Store.
3. Connect the iPhone to the computer. Open Sideloadly.
4. Drag `VoiceLink-1.0.4-unsigned.ipa` into Sideloadly. Type your Apple ID. Tap **Start**.
5. Enter your Apple ID password and the code if the iPhone asks.
6. On the iPhone, open **Settings > General > VPN & Device Management**, trust your Apple ID,
   then open VoiceLink.

A free Apple ID signs the app for **7 days**. After 7 days, run Sideloadly again to install it
again. A paid Apple Developer account is not needed. If you want a build that lasts longer,
tell us.

### To update on Android

Install the new APK over the old app. Your settings stay. When the app has a new version on
GitHub, the Home screen shows an update notice with an **Update** button.

### Requirements

- Android 7.0 (API 24) or newer. iPhone with iOS 15 or newer.
- Both phones on the same Wi-Fi network, or one phone on the hotspot of the other phone.
- The internet is not needed for calls.
- Microphone on both phones. Camera on the phone that scans the QR code.
