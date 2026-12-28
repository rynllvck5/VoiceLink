import 'dart:convert';
import 'dart:io';

import '../config/app_config.dart';

/// Details of a newer app version found on GitHub Releases.
class UpdateInfo {
  const UpdateInfo({
    required this.version,
    required this.tagName,
    required this.releaseUrl,
  });

  /// Version without the leading `v`, for example `1.0.3`.
  final String version;

  /// Release tag, for example `v1.0.3`.
  final String tagName;

  /// Web page of the release.
  final String releaseUrl;
}

/// Release notes of one app version, from GitHub Releases.
class ReleaseNotes {
  const ReleaseNotes({
    required this.version,
    required this.tagName,
    required this.title,
    required this.body,
  });

  /// Version without the leading `v`, for example `1.1.6`.
  final String version;

  /// Release tag, for example `v1.1.6`.
  final String tagName;

  /// Release name, for example `VoiceLink 1.1.6`.
  final String title;

  /// Release notes text (Markdown).
  final String body;
}

/// Checks GitHub Releases for a newer app version and for release notes.
///
/// The check is silent: when the phone is offline or GitHub does not answer,
/// it returns null and the app works as usual.
class UpdateService {
  const UpdateService();

  static const Duration _timeout = Duration(seconds: 5);

  Future<UpdateInfo?> checkForUpdate({String? currentVersion}) async {
    final current = currentVersion ?? AppConfig.appVersion;
    final json = await _getJson(AppConfig.latestReleaseApiUrl);
    if (json == null) {
      return null;
    }
    final tag = json['tag_name'];
    if (tag is! String || tag.trim().isEmpty) {
      return null;
    }
    final latest = normalizeVersion(tag);
    if (!isNewer(latest, normalizeVersion(current))) {
      return null;
    }
    final url = json['html_url'];
    return UpdateInfo(
      version: latest,
      tagName: tag.trim(),
      releaseUrl: url is String && url.startsWith('https://')
          ? url
          : AppConfig.releasesUrl,
    );
  }

  /// Notes of the release for [version] (for example `1.1.6`).
  ///
  /// Returns null when there is no release for this version yet, or when the
  /// phone is offline.
  Future<ReleaseNotes?> releaseNotes(String version) async {
    final clean = normalizeVersion(version);
    if (clean.isEmpty) {
      return null;
    }
    for (final tag in ['v$clean', clean]) {
      final json = await _getJson(AppConfig.releaseTagApiUrl(tag));
      if (json == null) {
        continue;
      }
      final body = json['body'];
      final name = json['name'];
      final tagName = json['tag_name'];
      if (body is! String || body.trim().isEmpty) {
        return null;
      }
      return ReleaseNotes(
        version: clean,
        tagName: tagName is String && tagName.trim().isNotEmpty
            ? tagName.trim()
            : tag,
        title: name is String && name.trim().isNotEmpty
            ? name.trim()
            : 'VoiceLink $clean',
        body: body.trim(),
      );
    }
    return null;
  }

  Future<Map<String, dynamic>?> _getJson(String url) async {
    final http = HttpClient()..connectionTimeout = _timeout;
    try {
      final request = await http.getUrl(Uri.parse(url)).timeout(_timeout);
      request.headers.set(HttpHeaders.acceptHeader, 'application/vnd.github+json');
      request.headers.set(HttpHeaders.userAgentHeader, 'VoiceLink');
      final response = await request.close().timeout(_timeout);
      if (response.statusCode != HttpStatus.ok) {
        return null;
      }
      final body = await response
          .transform(utf8.decoder)
          .join()
          .timeout(_timeout);
      final json = jsonDecode(body);
      return json is Map<String, dynamic> ? json : null;
    } on Object {
      return null;
    } finally {
      http.close(force: true);
    }
  }

  /// Remove a leading `v` and anything after `+` or `-`.
  static String normalizeVersion(String value) {
    var text = value.trim();
    if (text.startsWith('v') || text.startsWith('V')) {
      text = text.substring(1);
    }
    final cut = text.indexOf(RegExp(r'[+\-]'));
    if (cut >= 0) {
      text = text.substring(0, cut);
    }
    return text;
  }

  /// True when [latest] is a higher version than [current].
  static bool isNewer(String latest, String current) {
    final a = _parts(latest);
    final b = _parts(current);
    final length = a.length > b.length ? a.length : b.length;
    for (var i = 0; i < length; i++) {
      final x = i < a.length ? a[i] : 0;
      final y = i < b.length ? b[i] : 0;
      if (x != y) {
        return x > y;
      }
    }
    return false;
  }

  static List<int> _parts(String version) {
    return version
        .split('.')
        .map((part) => int.tryParse(part) ?? 0)
        .toList(growable: false);
  }
}
