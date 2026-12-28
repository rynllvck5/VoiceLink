import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:offline_voice/screens/call/call_controls.dart';
import 'package:offline_voice/services/audio_route.dart';

void main() {
  Future<void> pumpControls(
    WidgetTester tester, {
    required bool sharing,
    required bool busy,
    required VoidCallback onShare,
    bool peerShares = false,
    AudioOutputMode audioMode = AudioOutputMode.loudspeaker,
    bool headsetAvailable = false,
    VoidCallback? onAudio,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CallControls(
            muted: false,
            audioOutput: audioMode,
            headsetAvailable: headsetAvailable,
            sharingMusic: sharing,
            peerSharingMusic: peerShares,
            shareMusicBusy: busy,
            onToggleMute: () {},
            onAudioPressed: onAudio ?? () {},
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

  testWidgets('Audio button shows the active output icon and label', (
    tester,
  ) async {
    var taps = 0;
    await pumpControls(
      tester,
      sharing: false,
      busy: false,
      onShare: () {},
      audioMode: AudioOutputMode.loudspeaker,
      onAudio: () => taps++,
    );
    expect(find.byIcon(Icons.volume_up), findsOneWidget);
    expect(find.text('Speaker'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.volume_up));
    expect(taps, 1);

    await pumpControls(
      tester,
      sharing: false,
      busy: false,
      onShare: () {},
      audioMode: AudioOutputMode.phone,
      onAudio: () => taps++,
    );
    expect(find.byIcon(Icons.phone), findsOneWidget);
    expect(find.text('Phone'), findsOneWidget);

    await pumpControls(
      tester,
      sharing: false,
      busy: false,
      onShare: () {},
      audioMode: AudioOutputMode.headset,
      headsetAvailable: true,
      onAudio: () => taps++,
    );
    expect(find.byIcon(Icons.headset), findsOneWidget);
    expect(find.text('Headset'), findsOneWidget);
    expect(find.byIcon(Icons.arrow_drop_down), findsOneWidget);
  });

  testWidgets('Audio button has no menu arrow without a headset', (
    tester,
  ) async {
    await pumpControls(
      tester,
      sharing: false,
      busy: false,
      onShare: () {},
      headsetAvailable: false,
    );
    expect(find.byIcon(Icons.arrow_drop_down), findsNothing);
  });
}
