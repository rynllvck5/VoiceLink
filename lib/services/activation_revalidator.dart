import 'dart:async';

import 'package:flutter/widgets.dart';

import 'share_music_activation.dart';

/// Checks the saved Share Music key with the key server about every 7 days.
///
/// Runs when the app starts and when it comes back to the front. If the
/// phone is offline, it tries again after [retryDelay]. It does nothing in
/// a call and never blocks offline use.
class ActivationRevalidator with WidgetsBindingObserver {
  ActivationRevalidator({
    ShareMusicActivation? activation,
    this.retryDelay = const Duration(minutes: 10),
  }) : _activation = activation ?? ShareMusicActivation();

  final ShareMusicActivation _activation;
  final Duration retryDelay;

  Timer? _retryTimer;
  bool _started = false;
  bool _running = false;

  void start() {
    if (_started) {
      return;
    }
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    unawaited(maybeRevalidate());
  }

  void stop() {
    if (!_started) {
      return;
    }
    _started = false;
    WidgetsBinding.instance.removeObserver(this);
    _retryTimer?.cancel();
    _retryTimer = null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(maybeRevalidate());
    }
  }

  /// Checks the key when a check is due. Safe to call often.
  Future<void> maybeRevalidate() async {
    if (_running) {
      return;
    }
    _running = true;
    _retryTimer?.cancel();
    _retryTimer = null;
    try {
      final outcome = await _activation.revalidateIfDue();
      if (_started &&
          (outcome == RevalidationOutcome.offline ||
              outcome == RevalidationOutcome.error)) {
        // No internet or a server problem. Try again later.
        _retryTimer = Timer(retryDelay, () => unawaited(maybeRevalidate()));
      }
    } finally {
      _running = false;
    }
  }
}
