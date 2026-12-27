import 'dart:convert';

import '../config/app_config.dart';

/// Thrown when a signaling frame is malformed or too large.
class SignalProtocolException implements Exception {
  const SignalProtocolException(this.message);

  final String message;

  @override
  String toString() => 'SignalProtocolException: $message';
}

/// One message in the local signaling protocol (a JSON text frame).
///
/// Message types: `auth`, `auth_ok`, `offer`, `answer`, `ice`, `bye`, `error`.
sealed class SignalMessage {
  const SignalMessage();

  /// Value of the JSON `type` field.
  String get type;

  Map<String, Object?> toJson();

  /// JSON text to send over the WebSocket.
  String encode() => jsonEncode(toJson());

  /// Decode one text frame. Throws [SignalProtocolException] on bad input.
  static SignalMessage decode(String raw) {
    final int length;
    try {
      length = utf8.encode(raw).length;
    } on Object {
      throw const SignalProtocolException('Message is not valid text.');
    }
    if (length > AppConfig.maxSdpMessageBytes) {
      throw const SignalProtocolException('Message is too large.');
    }
    final Object? json;
    try {
      json = jsonDecode(raw);
    } on FormatException {
      throw const SignalProtocolException('Message is not valid JSON.');
    }
    if (json is! Map<String, dynamic>) {
      throw const SignalProtocolException('Message must be a JSON object.');
    }
    final SignalMessage message = _fromJson(json);
    final int limit = switch (message) {
      OfferMessage() || AnswerMessage() => AppConfig.maxSdpMessageBytes,
      _ => AppConfig.maxControlMessageBytes,
    };
    if (length > limit) {
      throw const SignalProtocolException('Message is too large.');
    }
    return message;
  }

  static SignalMessage _fromJson(Map<String, dynamic> json) {
    final type = json['type'];
    if (type is! String) {
      throw const SignalProtocolException('Message has no text type.');
    }
    return switch (type) {
      AuthMessage.typeName => AuthMessage.fromJson(json),
      AuthOkMessage.typeName => AuthOkMessage.fromJson(json),
      OfferMessage.typeName => OfferMessage.fromJson(json),
      AnswerMessage.typeName => AnswerMessage.fromJson(json),
      IceMessage.typeName => IceMessage.fromJson(json),
      MusicMessage.typeName => MusicMessage.fromJson(json),
      ByeMessage.typeName => ByeMessage.fromJson(json),
      ErrorMessage.typeName => ErrorMessage.fromJson(json),
      _ => throw SignalProtocolException('Unknown message type: $type'),
    };
  }
}

/// Guest → Host: first message. Contains the session ID, the token and the
/// guest's device name.
class AuthMessage extends SignalMessage {
  const AuthMessage({
    this.v = AppConfig.protocolVersion,
    required this.sessionId,
    required this.token,
    this.name = '',
  });

  static const String typeName = 'auth';

  final int v;
  final String sessionId;
  final String token;
  final String name;

  @override
  String get type => typeName;

  factory AuthMessage.fromJson(Map<String, dynamic> json) {
    final v = _intField(json, 'v');
    if (v != AppConfig.protocolVersion) {
      throw SignalProtocolException('Unsupported protocol version: $v');
    }
    final sessionId = _stringField(json, 'sid');
    final token = _stringField(json, 'tok');
    final name = _optionalStringField(json, 'name').trim();
    if (name.length > AppConfig.maxNameLength) {
      throw const SignalProtocolException('Field "name" is too long.');
    }
    return AuthMessage(v: v, sessionId: sessionId, token: token, name: name);
  }

  @override
  Map<String, Object?> toJson() => {
    'type': typeName,
    'v': v,
    'sid': sessionId,
    'tok': token,
    if (name.isNotEmpty) 'name': name,
  };
}

/// Host → Guest: the session ID and token were accepted.
class AuthOkMessage extends SignalMessage {
  const AuthOkMessage({this.v = AppConfig.protocolVersion, this.name = ''});

  static const String typeName = 'auth_ok';

  final int v;
  final String name;

  @override
  String get type => typeName;

  factory AuthOkMessage.fromJson(Map<String, dynamic> json) {
    final v = _intField(json, 'v');
    if (v != AppConfig.protocolVersion) {
      throw SignalProtocolException('Unsupported protocol version: $v');
    }
    final name = _optionalStringField(json, 'name').trim();
    if (name.length > AppConfig.maxNameLength) {
      throw const SignalProtocolException('Field "name" is too long.');
    }
    return AuthOkMessage(v: v, name: name);
  }

  @override
  Map<String, Object?> toJson() => {
    'type': typeName,
    'v': v,
    if (name.isNotEmpty) 'name': name,
  };
}

/// Host → Guest: WebRTC session description offer.
class OfferMessage extends SignalMessage {
  const OfferMessage({required this.sdp});

  static const String typeName = 'offer';

  final String sdp;

  @override
  String get type => typeName;

  factory OfferMessage.fromJson(Map<String, dynamic> json) =>
      OfferMessage(sdp: _sdpField(json, typeName));

  @override
  Map<String, Object?> toJson() => {
    'type': typeName,
    'sdp': {'type': typeName, 'sdp': sdp},
  };
}

/// Guest → Host: WebRTC session description answer.
class AnswerMessage extends SignalMessage {
  const AnswerMessage({required this.sdp});

  static const String typeName = 'answer';

  final String sdp;

  @override
  String get type => typeName;

  factory AnswerMessage.fromJson(Map<String, dynamic> json) =>
      AnswerMessage(sdp: _sdpField(json, typeName));

  @override
  Map<String, Object?> toJson() => {
    'type': typeName,
    'sdp': {'type': typeName, 'sdp': sdp},
  };
}

/// Both directions: one ICE candidate.
class IceMessage extends SignalMessage {
  const IceMessage({required this.candidate, this.sdpMid, this.sdpMLineIndex});

  static const String typeName = 'ice';

  final String candidate;
  final String? sdpMid;
  final int? sdpMLineIndex;

  @override
  String get type => typeName;

  factory IceMessage.fromJson(Map<String, dynamic> json) {
    final raw = json['candidate'];
    if (raw is! Map<String, dynamic>) {
      throw const SignalProtocolException(
        'Field "candidate" must be an object.',
      );
    }
    final candidate = raw['candidate'];
    if (candidate is! String) {
      throw const SignalProtocolException(
        'Field "candidate" must contain the candidate text.',
      );
    }
    final sdpMid = raw['sdpMid'];
    if (sdpMid != null && sdpMid is! String) {
      throw const SignalProtocolException('Field "sdpMid" must be text.');
    }
    final sdpMLineIndex = raw['sdpMLineIndex'];
    if (sdpMLineIndex != null && sdpMLineIndex is! int) {
      throw const SignalProtocolException(
        'Field "sdpMLineIndex" must be a number.',
      );
    }
    return IceMessage(
      candidate: candidate,
      sdpMid: sdpMid as String?,
      sdpMLineIndex: sdpMLineIndex as int?,
    );
  }

  @override
  Map<String, Object?> toJson() => {
    'type': typeName,
    'candidate': {
      'candidate': candidate,
      'sdpMid': sdpMid,
      'sdpMLineIndex': sdpMLineIndex,
    },
  };
}

/// Both directions: the sender started or stopped sharing phone sound.
class MusicMessage extends SignalMessage {
  const MusicMessage({required this.on});

  static const String typeName = 'music';

  /// True when the sender is sharing music. False when it stopped.
  final bool on;

  @override
  String get type => typeName;

  factory MusicMessage.fromJson(Map<String, dynamic> json) =>
      MusicMessage(on: _boolField(json, 'on'));

  @override
  Map<String, Object?> toJson() => {'type': typeName, 'on': on};
}

/// Both directions: end the session.
class ByeMessage extends SignalMessage {
  const ByeMessage({this.reason = ''});

  static const String typeName = 'bye';

  final String reason;

  @override
  String get type => typeName;

  factory ByeMessage.fromJson(Map<String, dynamic> json) =>
      ByeMessage(reason: _optionalStringField(json, 'reason'));

  @override
  Map<String, Object?> toJson() => {'type': typeName, 'reason': reason};
}

/// Both directions: report a problem.
class ErrorMessage extends SignalMessage {
  const ErrorMessage({required this.code, this.message = ''});

  static const String typeName = 'error';

  final String code;
  final String message;

  @override
  String get type => typeName;

  factory ErrorMessage.fromJson(Map<String, dynamic> json) => ErrorMessage(
    code: _stringField(json, 'code'),
    message: _optionalStringField(json, 'message'),
  );

  @override
  Map<String, Object?> toJson() => {
    'type': typeName,
    'code': code,
    'message': message,
  };
}

String _stringField(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! String) {
    throw SignalProtocolException('Field "$key" must be text.');
  }
  return value;
}

int _intField(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! int) {
    throw SignalProtocolException('Field "$key" must be a number.');
  }
  return value;
}

bool _boolField(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! bool) {
    throw SignalProtocolException('Field "$key" must be true or false.');
  }
  return value;
}

String _optionalStringField(
  Map<String, dynamic> json,
  String key, {
  String fallback = '',
}) {
  final value = json[key];
  if (value == null) {
    return fallback;
  }
  if (value is! String) {
    throw SignalProtocolException('Field "$key" must be text.');
  }
  return value;
}

String _sdpField(Map<String, dynamic> json, String expectedType) {
  final raw = json['sdp'];
  if (raw is! Map<String, dynamic>) {
    throw const SignalProtocolException(
      'Field "sdp" must be an object with type and sdp.',
    );
  }
  final innerType = raw['type'];
  if (innerType is! String || innerType != expectedType) {
    throw SignalProtocolException('SDP type must be "$expectedType".');
  }
  final sdp = raw['sdp'];
  if (sdp is! String) {
    throw const SignalProtocolException('Field "sdp" must be text.');
  }
  return sdp;
}
