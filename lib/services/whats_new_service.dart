import 'package:shared_preferences/shared_preferences.dart';

import '../config/app_config.dart';
import 'update_service.dart';

/// Keeps the What's New notes for the installed version and remembers
/// whether the user has seen them.
///
/// The notes come from the GitHub release of the installed version, so the
/// developer only writes the release notes when publishing a new release.
class WhatsNewService {
  WhatsNewService({
    this.preferences,
    this.updateService = const UpdateService(),
    String? version,
  }) : _version = version ?? AppConfig.appVersion;

  static const String _keyViewedVersion = 'whats_new_viewed_version';
  static const String _keyCachedVersion = 'whats_new_cached_version';
  static const String _keyCachedTag = 'whats_new_cached_tag';
  static const String _keyCachedTitle = 'whats_new_cached_title';
  static const String _keyCachedBody = 'whats_new_cached_body';

  /// Optional injection for tests. Made on first use when null.
  SharedPreferencesAsync? preferences;
  final UpdateService updateService;
  final String _version;

  /// Saved settings, or null when storage is not available.
  SharedPreferencesAsync? get _prefs {
    if (preferences != null) {
      return preferences;
    }
    try {
      preferences = SharedPreferencesAsync();
    } on Object {
      return null;
    }
    return preferences;
  }

  /// Returns the notes for the installed version. Uses the saved copy when
  /// the phone is offline.
  Future<ReleaseNotes?> load({bool refresh = true}) async {
    final cached = await _readCache();
    if (!refresh) {
      return cached;
    }
    final fetched = await updateService.releaseNotes(_version);
    if (fetched != null) {
      await _writeCache(fetched);
      return fetched;
    }
    return cached;
  }

  /// True when the user has not seen the notes for [version].
  Future<bool> isUnread(String version) async {
    final prefs = _prefs;
    if (prefs == null) {
      return false;
    }
    try {
      final viewed = await prefs.getString(_keyViewedVersion);
      return viewed != version;
    } on Object {
      return false;
    }
  }

  /// Marks the notes for [version] as seen.
  Future<void> markViewed(String version) async {
    final prefs = _prefs;
    if (prefs == null) {
      return;
    }
    try {
      await prefs.setString(_keyViewedVersion, version);
    } on Object {
      // Not saved. The badge shows again next time.
    }
  }

  Future<ReleaseNotes?> _readCache() async {
    final prefs = _prefs;
    if (prefs == null) {
      return null;
    }
    try {
      final version = await prefs.getString(_keyCachedVersion);
      final body = await prefs.getString(_keyCachedBody);
      if (version == null || version != _version || body == null || body.isEmpty) {
        return null;
      }
      final title = await prefs.getString(_keyCachedTitle);
      final tag = await prefs.getString(_keyCachedTag);
      return ReleaseNotes(
        version: version,
        tagName: tag ?? 'v$version',
        title: title ?? 'VoiceLink $version',
        body: body,
      );
    } on Object {
      return null;
    }
  }

  Future<void> _writeCache(ReleaseNotes notes) async {
    final prefs = _prefs;
    if (prefs == null) {
      return;
    }
    try {
      await prefs.setString(_keyCachedVersion, notes.version);
      await prefs.setString(_keyCachedTag, notes.tagName);
      await prefs.setString(_keyCachedTitle, notes.title);
      await prefs.setString(_keyCachedBody, notes.body);
    } on Object {
      // Not saved. The notes still show this time.
    }
  }
}
