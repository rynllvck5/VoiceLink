import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';

/// Runs when the user taps "End call" in the call notification.
typedef EndCallHandler = void Function();

@pragma('vm:entry-point')
void _callTaskCallback() {
  FlutterForegroundTask.setTaskHandler(CallTaskHandler());
}

/// Task handler inside the foreground service. It only listens for the
/// "End call" notification button.
class CallTaskHandler extends TaskHandler {
  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {}

  @override
  void onRepeatEvent(DateTime timestamp) {}

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {}

  @override
  void onNotificationButtonPressed(String id) {
    if (id == CallBackgroundService.endCallButtonId) {
      FlutterForegroundTask.sendDataToMain(
        CallBackgroundService.endCallAction,
      );
    }
  }
}

/// Keeps the call alive in the background on Android: a foreground service
/// of type `microphone`, a wake lock and an ongoing notification with an
/// "End call" button.
abstract final class CallBackgroundService {
  static const int _serviceId = 701;
  static const String endCallButtonId = 'end_call';
  static const String endCallAction = 'end_call';

  static EndCallHandler? _onEndCall;
  static bool _initialized = false;
  static bool _listening = false;

  /// Set the notification options once at app start.
  static void init() {
    if (_initialized) {
      return;
    }
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'offline_voice_call',
        channelName: 'Ongoing call',
        channelDescription: 'Shown while a VoiceLink call is active.',
        channelImportance: NotificationChannelImportance.LOW,
        priority: NotificationPriority.LOW,
        onlyAlertOnce: true,
        showWhen: false,
      ),
      iosNotificationOptions: const IOSNotificationOptions(
        showNotification: false,
        playSound: false,
      ),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.nothing(),
        autoRunOnBoot: false,
        autoRunOnMyPackageReplaced: false,
        allowWakeLock: true,
        allowWifiLock: true,
        allowAutoRestart: false,
        // Keep the service alive when the app goes to the background or the
        // screen turns off. (stopWithTask: true stops the service as soon as
        // the activity pauses, which ended the call.)
        stopWithTask: false,
      ),
    );
    _initialized = true;
  }

  /// Start the ongoing call notification. [onEndCall] runs when the user
  /// taps "End call" in the notification.
  static Future<void> start({
    required String peerName,
    required EndCallHandler onEndCall,
  }) async {
    init();
    _onEndCall = onEndCall;
    if (!_listening) {
      FlutterForegroundTask.addTaskDataCallback(_onTaskData);
      _listening = true;
    }
    const buttons = <NotificationButton>[
      NotificationButton(id: endCallButtonId, text: 'End call'),
    ];
    const title = 'VoiceLink call in progress';
    final text = 'Call with $peerName';
    try {
      final permission =
          await FlutterForegroundTask.checkNotificationPermission();
      if (permission != NotificationPermission.granted) {
        await FlutterForegroundTask.requestNotificationPermission();
      }
      if (await FlutterForegroundTask.isRunningService) {
        await FlutterForegroundTask.updateService(
          notificationTitle: title,
          notificationText: text,
          notificationButtons: buttons,
        );
        return;
      }
      await FlutterForegroundTask.startService(
        serviceId: _serviceId,
        serviceTypes: const <ForegroundServiceTypes>[
          ForegroundServiceTypes.microphone,
        ],
        notificationTitle: title,
        notificationText: text,
        notificationButtons: buttons,
        callback: _callTaskCallback,
      );
    } on Object catch (error) {
      debugPrint('Call background service could not start: $error');
    }
  }

  /// Stop the notification and the foreground service.
  static Future<void> stop() async {
    _onEndCall = null;
    try {
      if (await FlutterForegroundTask.isRunningService) {
        await FlutterForegroundTask.stopService();
      }
    } on Object catch (error) {
      debugPrint('Call background service could not stop: $error');
    }
  }

  static void _onTaskData(Object data) {
    final action = data is Map ? data['action'] : data;
    if (action == endCallAction) {
      _onEndCall?.call();
    }
  }
}
