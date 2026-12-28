import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

/// Where the call sound plays.
enum AudioOutputMode {
  loudspeaker('loudspeaker', 'Speaker', 'Loudspeaker'),
  phone('phone', 'Phone', 'Phone'),
  headset('headset', 'Headset', 'Headset');

  const AudioOutputMode(this.wireName, this.shortLabel, this.menuLabel);

  /// Name used by the Android side.
  final String wireName;

  /// Label under the call button.
  final String shortLabel;

  /// Label in the audio output menu.
  final String menuLabel;

  static AudioOutputMode fromWire(String? value) {
    for (final mode in values) {
      if (mode.wireName == value) {
        return mode;
      }
    }
    return loudspeaker;
  }
}

/// Active audio output and whether a headset is connected.
class AudioRouteState {
  const AudioRouteState({
    required this.mode,
    required this.headsetAvailable,
    this.notice,
  });

  final AudioOutputMode mode;
  final bool headsetAvailable;

  /// Optional short message from Android, for example when a Bluetooth
  /// speaker cannot play call audio.
  final String? notice;
}

/// Sends audio output changes to Android and listens for route changes.
abstract final class AudioRoute {
  static const MethodChannel _channel = MethodChannel(
    'com.offlinevoice.app/audio_route',
  );
  static final StreamController<AudioRouteState> _controller =
      StreamController<AudioRouteState>.broadcast();
  static AudioRouteState _state = const AudioRouteState(
    mode: AudioOutputMode.loudspeaker,
    headsetAvailable: false,
  );
  static bool _handlerSet = false;

  /// Last state reported by Android.
  static AudioRouteState get current => _state;

  /// New states when the user or Android changes the audio output.
  static Stream<AudioRouteState> get events => _controller.stream;

  static void _ensureHandler() {
    if (_handlerSet) {
      return;
    }
    _handlerSet = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'routeChanged') {
        _update(call.arguments);
      }
      return null;
    });
  }

  static void _update(Object? arguments) {
    if (arguments is! Map) {
      return;
    }
    final map = Map<Object?, Object?>.from(arguments);
    final state = AudioRouteState(
      mode: AudioOutputMode.fromWire(map['mode'] as String?),
      headsetAvailable: map['headsetAvailable'] == true,
      notice: map['notice'] as String?,
    );
    _state = state;
    if (!_controller.isClosed) {
      _controller.add(state);
    }
  }

  /// Start call audio in [mode].
  static Future<void> start({required AudioOutputMode mode}) async {
    if (!Platform.isAndroid) {
      return;
    }
    _ensureHandler();
    final result = await _channel.invokeMethod<Map<Object?, Object?>>(
      'start',
      <String, dynamic>{'mode': mode.wireName},
    );
    _update(result);
  }

  /// Switch to [mode].
  static Future<void> select(AudioOutputMode mode) async {
    if (!Platform.isAndroid) {
      return;
    }
    _ensureHandler();
    final result = await _channel.invokeMethod<Map<Object?, Object?>>(
      'select',
      <String, dynamic>{'mode': mode.wireName},
    );
    _update(result);
  }

  /// End call audio and release the audio route.
  static Future<void> stop() async {
    if (!Platform.isAndroid) {
      return;
    }
    await _channel.invokeMethod<void>('stop');
  }
}
