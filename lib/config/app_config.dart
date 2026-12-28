/// App-wide constants for pairing and local signaling.
abstract final class AppConfig {
  /// App name shown to users.
  static const String appName = 'VoiceLink';

  /// Current app version. Keep in sync with `version` in pubspec.yaml.
  static const String appVersion = '1.1.7';

  /// GitHub repository for releases and update checks.
  static const String githubRepo = 'rynllvck5/VoiceLink';
  static const String releasesUrl =
      'https://github.com/rynllvck5/VoiceLink/releases';
  static const String latestReleasePageUrl =
      'https://github.com/rynllvck5/VoiceLink/releases/latest';
  static const String latestReleaseApiUrl =
      'https://api.github.com/repos/rynllvck5/VoiceLink/releases/latest';

  /// API URL of the release for one version tag, for example `v1.1.6`.
  static String releaseTagApiUrl(String tag) =>
      'https://api.github.com/repos/rynllvck5/VoiceLink/releases/tags/$tag';

  /// Version of the QR payload and the signaling protocol.
  static const int protocolVersion = 1;

  /// Host closes a connection that does not sign in within this time.
  static const Duration authTimeout = Duration(seconds: 5);

  /// Guest gives up if it cannot reach the host and sign in within this time.
  static const Duration connectTimeout = Duration(seconds: 10);

  /// Maximum size of control messages (bytes, UTF-8).
  static const int maxControlMessageBytes = 4 * 1024;

  /// Maximum size of offer and answer messages (bytes, UTF-8).
  static const int maxSdpMessageBytes = 64 * 1024;

  /// Valid port range in a QR code.
  static const int minPort = 1024;
  static const int maxPort = 65535;

  /// Length of a session ID (characters).
  static const int sessionIdLength = 8;

  /// Length of a session token in hex characters (32 hex = 128 bits).
  static const int tokenLength = 32;

  /// Maximum length of a device name in signaling messages.
  static const int maxNameLength = 40;

  /// A call ends if the voice connection is not ready within this time.
  static const Duration callConnectTimeout = Duration(seconds: 15);

  /// A call ends if a lost connection does not come back within this time.
  static const Duration reconnectTimeout = Duration(seconds: 10);

  /// Email address that receives user feedback from the app.
  static const String feedbackEmail = 'abuan.dev5@gmail.com';

  /// Developer social media profiles (Settings > Connect with Me).
  static const String facebookUrl = 'https://www.facebook.com/ren.dev.2026';
  static const String tiktokUrl = 'https://www.tiktok.com/@_rrnvck';

  /// Share Music activation server (Cloudflare Worker, see `server/`).
  static const String shareMusicActivateUrl =
      'https://voicelink-keys.abuanrenren4.workers.dev/activate';
  static const String shareMusicRevalidateUrl =
      'https://voicelink-keys.abuanrenren4.workers.dev/revalidate';

  /// Ed25519 public key (base64) that checks Share Music tickets offline.
  /// The matching private key is a Worker secret (made by `server/setup.mjs`).
  static const String shareMusicPublicKey =
      'YkcL4qeJjy0Bk/xmW8K2Q/kuUQLjq0bVPvhyL4Jq8Kw=';

  /// Target audio: Opus mono, 48 kHz, capped at 32 kbps (target 24–32 kbps).
  static const int audioSampleRate = 48000;
  static const int audioChannelCount = 1;
  static const int maxAudioBitrateBps = 32000;

  /// Higher Opus mono bitrate while Share Music is active (64 kbps).
  static const int musicAudioBitrateBps = 64000;
}
