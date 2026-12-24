import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:offline_voice/models/session_info.dart';
import 'package:offline_voice/signaling/protocol.dart';
import 'package:offline_voice/signaling/signaling_client.dart';
import 'package:offline_voice/signaling/signaling_server.dart';

String flipFirstChar(String value) {
  final first = value[0] == '0' ? '1' : '0';
  return first + value.substring(1);
}

void main() {
  late SignalingServer server;
  late SessionInfo session;

  setUp(() async {
    server = SignalingServer(
      hostIp: '127.0.0.1',
      localName: 'Host Phone',
      authTimeout: const Duration(milliseconds: 500),
    );
    session = await server.start();
  });

  tearDown(() async {
    await server.close();
  });

  test('start returns a session with a bound port', () {
    expect(session.port, greaterThan(0));
    expect(session.ip, '127.0.0.1');
    expect(session.sessionId, isNotEmpty);
    expect(SessionInfo.isValidToken(session.token), isTrue);
    expect(server.hasGuest, isFalse);
  });

  test('valid guest joins and host and guest exchange offer and answer', () async {
    final joined = server.events.firstWhere((event) => event is GuestJoined);
    final guestAnswer = server.events
        .firstWhere((event) => event is GuestMessageReceived);

    final client = SignalingClient(
      info: session,
      localName: 'Guest Phone',
      connectTimeout: const Duration(seconds: 5),
    );
    final offerFuture = client.events.firstWhere(
      (event) => event is SignalingClientMessage &&
          event.message is OfferMessage,
    );

    await client.connect();
    expect(client.hostName, 'Host Phone');
    expect(server.hasGuest, isTrue);

    final joinedEvent = await joined as GuestJoined;
    expect(joinedEvent.name, 'Guest Phone');

    expect(server.send(const OfferMessage(sdp: 'dummy-offer')), isTrue);
    final offerEvent = await offerFuture as SignalingClientMessage;
    expect((offerEvent.message as OfferMessage).sdp, 'dummy-offer');

    expect(client.send(const AnswerMessage(sdp: 'dummy-answer')), isTrue);
    final answerEvent = await guestAnswer as GuestMessageReceived;
    expect((answerEvent.message as AnswerMessage).sdp, 'dummy-answer');

    await client.close();
  });

  test('wrong token is refused with invalid_token', () async {
    final refused = server.events.firstWhere(
      (event) => event is ConnectionRefused,
    );
    final badInfo = SessionInfo(
      ip: session.ip,
      port: session.port,
      sessionId: session.sessionId,
      token: flipFirstChar(session.token),
    );
    final client = SignalingClient(info: badInfo, localName: 'Guest Phone');

    await expectLater(
      client.connect(),
      throwsA(
        isA<SignalingClientException>().having(
          (error) => error.code,
          'code',
          'invalid_token',
        ),
      ),
    );
    final refusedEvent = await refused as ConnectionRefused;
    expect(refusedEvent.code, 'invalid_token');
    expect(server.hasGuest, isFalse);
  });

  test('wrong session ID is refused with invalid_token', () async {
    final refused = server.events.firstWhere(
      (event) => event is ConnectionRefused,
    );
    final badInfo = SessionInfo(
      ip: session.ip,
      port: session.port,
      sessionId: flipFirstChar(session.sessionId),
      token: session.token,
    );
    final client = SignalingClient(info: badInfo, localName: 'Guest Phone');

    await expectLater(
      client.connect(),
      throwsA(
        isA<SignalingClientException>().having(
          (error) => error.code,
          'code',
          'invalid_token',
        ),
      ),
    );
    expect((await refused as ConnectionRefused).code, 'invalid_token');
    expect(server.hasGuest, isFalse);
  });

  test('second guest gets busy while the first guest is connected', () async {
    final first = SignalingClient(info: session, localName: 'Guest One');
    await first.connect();

    final busy = server.events.firstWhere(
      (event) => event is ConnectionRefused && event.code == 'busy',
    );
    final second = SignalingClient(info: session, localName: 'Guest Two');
    await expectLater(
      second.connect(),
      throwsA(
        isA<SignalingClientException>().having(
          (error) => error.code,
          'code',
          'busy',
        ),
      ),
    );
    expect((await busy as ConnectionRefused).code, 'busy');
    expect(server.hasGuest, isTrue);

    await first.close();
  });

  test('host refuses a connection whose first message is not auth', () async {
    final refused = server.events.firstWhere(
      (event) => event is ConnectionRefused,
    );
    final socket = await WebSocket.connect(
      'ws://${session.ip}:${session.port}',
    );
    socket.add(const ByeMessage(reason: 'test').encode());

    final event = await refused.timeout(const Duration(seconds: 3))
        as ConnectionRefused;
    expect(event.code, 'auth_required');
    await socket.close();
  });

  test('host closes a silent connection after the auth timeout', () async {
    final refused = server.events.firstWhere(
      (event) => event is ConnectionRefused,
    );
    final socket = await WebSocket.connect(
      'ws://${session.ip}:${session.port}',
    );

    final event = await refused.timeout(const Duration(seconds: 3))
        as ConnectionRefused;
    expect(event.code, 'timeout');
    await socket.close();
  });

  test('host refuses a malformed first message', () async {
    final refused = server.events.firstWhere(
      (event) => event is ConnectionRefused,
    );
    final socket = await WebSocket.connect(
      'ws://${session.ip}:${session.port}',
    );
    socket.add('not json');

    final event = await refused.timeout(const Duration(seconds: 3))
        as ConnectionRefused;
    expect(event.code, 'bad_message');
    await socket.close();
  });

  test('host close sends bye and ends the guest connection', () async {
    final client = SignalingClient(info: session, localName: 'Guest Phone');
    await client.connect();
    final closed = client.events.firstWhere(
      (event) => event is SignalingClientClosed,
    );

    await server.close();

    final event = await closed.timeout(const Duration(seconds: 3))
        as SignalingClientClosed;
    expect(event.reason, isNotEmpty);
    expect(client.isClosed, isTrue);
  });

  test('guest gets a clear error when the host cannot be reached', () async {
    final port = session.port;
    await server.close();
    final gone = SessionInfo(
      ip: session.ip,
      port: port,
      sessionId: session.sessionId,
      token: session.token,
    );
    final client = SignalingClient(info: gone, localName: 'Guest Phone');

    await expectLater(
      client.connect(),
      throwsA(
        isA<SignalingClientException>().having(
          (error) => error.code,
          'code',
          'unreachable',
        ),
      ),
    );
  });

  test('server refuses connections after close', () async {
    final port = session.port;
    await server.close();
    await expectLater(
      WebSocket.connect('ws://127.0.0.1:$port'),
      throwsA(isA<SocketException>()),
    );
  });
}
