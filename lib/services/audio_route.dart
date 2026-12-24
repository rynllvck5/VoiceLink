import 'dart:io';

import 'package:flutter/services.dart';

/// Sends speaker, earpiece and Bluetooth route changes to Android.
abstract final class AudioRoute {
  static const MethodChannel _channel = MethodChannel(
    'com.offlinevoice.app/audio_route',
  );

  /// Start call audio with the loudspeaker on or off.
  static Future<void> start({required bool speakerOn}) async {
    if (!Platform.isAndroid) {
      return;
    }
    await _channel.invokeMethod<void>(
      'start',
      <String, dynamic>{'speakerOn': speakerOn},
    );
  }

  /// Switch between the loudspeaker (on) and the earpiece or a connected
  /// headset (off).
  static Future<void> setSpeakerOn(bool on) async {
    if (!Platform.isAndroid) {
      return;
    }
    await _channel.invokeMethod<void>(
      'setSpeakerOn',
      <String, dynamic>{'speakerOn': on},
    );
  }

  /// End call audio and release the audio route.
  static Future<void> stop() async {
    if (!Platform.isAndroid) {
      return;
    }
    await _channel.invokeMethod<void>('stop');
  }
}
