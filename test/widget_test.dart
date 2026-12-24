import 'package:flutter_test/flutter_test.dart';
import 'package:offline_voice/app.dart';

void main() {
  testWidgets('Home screen shows the main actions', (tester) async {
    await tester.pumpWidget(const OfflineVoiceApp());

    expect(find.text('VoiceLink'), findsOneWidget);
    expect(find.text('Create Connection'), findsOneWidget);
    expect(find.text('Join Connection'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
  });
}
