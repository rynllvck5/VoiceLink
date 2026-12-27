import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:offline_voice/screens/call/call_controls.dart';

void main() {
  Future<void> pumpControls(
    WidgetTester tester, {
    required bool sharing,
    required bool busy,
    required VoidCallback onShare,
    bool peerShares = false,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CallControls(
            muted: false,
            speakerOn: true,
            sharingMusic: sharing,
            peerSharingMusic: peerShares,
            shareMusicBusy: busy,
            onToggleMute: () {},
            onToggleSpeaker: () {},
            onToggleShareMusic: onShare,
            onEndCall: () {},
          ),
        ),
      ),
    );
  }

  testWidgets('Share Music button shows the sharing state', (tester) async {
    var taps = 0;
    await pumpControls(
      tester,
      sharing: false,
      busy: false,
      onShare: () => taps++,
    );
    expect(find.text('Share Music'), findsOneWidget);
    expect(find.text('Stop sharing'), findsNothing);

    await tester.tap(find.byIcon(Icons.music_note));
    expect(taps, 1);

    await pumpControls(
      tester,
      sharing: true,
      busy: false,
      onShare: () => taps++,
    );
    expect(find.text('Stop sharing'), findsOneWidget);
    expect(find.text('Share Music'), findsNothing);
  });

  testWidgets('Share Music button is disabled when the other phone shares', (
    tester,
  ) async {
    var taps = 0;
    await pumpControls(
      tester,
      sharing: false,
      busy: false,
      peerShares: true,
      onShare: () => taps++,
    );
    expect(find.text('Other shares'), findsOneWidget);
    expect(find.text('Share Music'), findsNothing);
    await tester.tap(find.byIcon(Icons.music_note));
    expect(taps, 0);
  });

  testWidgets('Share Music button ignores taps while busy', (tester) async {
    var taps = 0;
    await pumpControls(
      tester,
      sharing: false,
      busy: true,
      onShare: () => taps++,
    );
    await tester.tap(find.byType(CircularProgressIndicator));
    expect(taps, 0);
  });
}
