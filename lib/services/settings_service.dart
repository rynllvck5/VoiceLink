import 'package:shared_preferences/shared_preferences.dart';

/// Local app settings stored on the device only (no cloud).
class SettingsService {
  SettingsService([SharedPreferencesAsync? preferences])
    : _preferences = preferences ?? SharedPreferencesAsync();

  final SharedPreferencesAsync _preferences;

  static const String defaultDeviceName = 'My Phone';
  static const String _keyDeviceName = 'device_name';
  static const String _keySpeakerDefault = 'speaker_default';

  Future<String> getDeviceName() async {
    final value = await _preferences.getString(_keyDeviceName);
    return (value == null || value.trim().isEmpty)
        ? defaultDeviceName
        : value.trim();
  }

  Future<void> setDeviceName(String value) async {
    final trimmed = value.trim();
    await _preferences.setString(
      _keyDeviceName,
      trimmed.isEmpty ? defaultDeviceName : trimmed,
    );
  }

  Future<bool> getSpeakerDefault() async {
    final value = await _preferences.getBool(_keySpeakerDefault);
    return value ?? true;
  }

  Future<void> setSpeakerDefault(bool value) async {
    await _preferences.setBool(_keySpeakerDefault, value);
  }
}
