import 'dart:ui' show Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:offline_voice/app.dart';

void main() {
  testWidgets('Home screen shows the main actions', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const OfflineVoiceApp());

    expect(find.text('VoiceLink'), findsOneWidget);
    expect(find.text('Create Connection'), findsOneWidget);
    expect(find.text('Join Connection'), findsOneWidget);
    expect(find.text('How to use'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Send feedback'), findsOneWidget);
  });
}
