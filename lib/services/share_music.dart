import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

/// Result of asking Android to start Share Music.
enum ShareMusicStartStatus { started, denied, unsupported, failed }

/// Native Share Music control (Android 10 or newer).
///
/// Android shows its own consent box. After that, VoiceLink captures the
/// sound the phone plays from other apps and mixes it into the call.
abstract final class ShareMusic {
  static const MethodChannel _channel = MethodChannel(
    'com.offlinevoice.app/share_music',
  );

  static final StreamController<String> _events =
      StreamController<String>.broadcast();
  static bool _listening = false;

  /// Native state changes after start: `stopped` or `error`.
  static Stream<String> get events => _events.stream;

  /// Ask for the Android consent and start sharing the phone sound.
  static Future<ShareMusicStartStatus> start() async {
    if (!Platform.isAndroid) {
      return ShareMusicStartStatus.unsupported;
    }
    _listen();
    try {
      await _channel
          .invokeMethod<void>('start')
          .timeout(const Duration(seconds: 180));
      return ShareMusicStartStatus.started;
    } on TimeoutException {
      try {
        await _channel.invokeMethod<void>('stop');
      } on Object {
        // Nothing to stop.
      }
      return ShareMusicStartStatus.failed;
    } on PlatformException catch (error) {
      return switch (error.code) {
        'denied' => ShareMusicStartStatus.denied,
        'unsupported' => ShareMusicStartStatus.unsupported,
        _ => ShareMusicStartStatus.failed,
      };
    } on MissingPluginException {
      return ShareMusicStartStatus.unsupported;
    } on Object {
      return ShareMusicStartStatus.failed;
    }
  }

  /// Stop sharing and release the capture.
  static Future<void> stop() async {
    if (!Platform.isAndroid) {
      return;
    }
    try {
      await _channel.invokeMethod<void>('stop');
    } on Object {
      // The capture is already stopped.
    }
  }

  static void _listen() {
    if (_listening) {
      return;
    }
    _listening = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'stateChanged') {
        final state = call.arguments;
        if (state is String) {
          _events.add(state);
        }
      }
      return null;
    });
  }
}
