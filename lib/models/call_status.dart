/// Status of a voice call, shown on the call screen.
enum CallStatus {
  connecting,
  connected,
  reconnecting,
  ended;

  /// Plain text label for the status pill.
  String get label => switch (this) {
    CallStatus.connecting => 'Connecting…',
    CallStatus.connected => 'Connected',
    CallStatus.reconnecting => 'Reconnecting…',
    CallStatus.ended => 'Call ended',
  };
}
