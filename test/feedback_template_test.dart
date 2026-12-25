import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:offline_voice/screens/home/feedback_screen.dart';
import 'package:offline_voice/services/feedback_mail.dart';

void main() {
  Future<Uri> pumpAndSend(WidgetTester tester, {bool typeOwn = false}) async {
    tester.view.physicalSize = const Size(1080, 3600);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    Uri? sent;
    await tester.pumpWidget(
      MaterialApp(
        home: FeedbackScreen(
          initialCategory: FeedbackCategory.keyRequest,
          launchEmail: (uri) async {
            sent = uri;
            return true;
          },
        ),
      ),
    );
    expect(find.text(FeedbackScreen.keyRequestTemplate), findsOneWidget);

    if (typeOwn) {
      await tester.tap(find.byType(TextField));
      await tester.pump();
      expect(find.text(FeedbackScreen.keyRequestTemplate), findsNothing);
      await tester.enterText(find.byType(TextField), 'My own message');
      await tester.pump();
    }

    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();
    return sent!;
  }

  testWidgets('sends the template when the text box is not touched', (
    tester,
  ) async {
    final uri = await pumpAndSend(tester);
    expect(
      uri.query,
      contains(
        'body=Hi%2C%20I%20want%20to%20request%20a%20Share%20Music%20key%20for%20my%20phone.',
      ),
    );
  });

  testWidgets('first tap removes the template and sends the typed message', (
    tester,
  ) async {
    final uri = await pumpAndSend(tester, typeOwn: true);
    expect(uri.query, contains('body=My%20own%20message'));
  });
}
