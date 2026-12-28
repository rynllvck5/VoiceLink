import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_voice/config/app_config.dart';
import 'package:offline_voice/services/update_service.dart';
import 'package:offline_voice/widgets/update_required_dialog.dart';

void main() {
  group('UpdateService version comparison', () {
    test('compares numbers, not strings', () {
      expect(UpdateService.isNewer('1.1.10', '1.1.9'), isTrue);
      expect(UpdateService.isNewer('1.1.9', '1.1.10'), isFalse);
      expect(UpdateService.isNewer('1.2', '1.1.9'), isTrue);
      expect(UpdateService.isNewer('2.0.0', '1.9.9'), isTrue);
      expect(UpdateService.isNewer('1.1.6', '1.1.6'), isFalse);
      expect(UpdateService.isNewer('1.1.5', '1.1.6'), isFalse);
    });

    test('normalizes tags and build numbers', () {
      expect(UpdateService.normalizeVersion('v1.1.6'), '1.1.6');
      expect(UpdateService.normalizeVersion('1.1.6+4012'), '1.1.6');
      expect(UpdateService.normalizeVersion(' V1.1.6-beta '), '1.1.6');
    });
  });

  testWidgets('Update dialog cannot be closed and opens the latest release',
      (tester) async {
    Uri? opened;
    await tester.pumpWidget(
      MaterialApp(
        home: UpdateRequiredDialog(
          openUrl: (uri) async {
            opened = uri;
            return true;
          },
        ),
      ),
    );

    expect(find.text('Update Required'), findsOneWidget);
    expect(find.text(UpdateRequiredDialog.message), findsOneWidget);
    expect(find.text('Update Now'), findsOneWidget);

    // Android back button does not close the dialog.
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.text('Update Required'), findsOneWidget);

    await tester.tap(find.text('Update Now'));
    await tester.pump();
    expect(opened.toString(), AppConfig.latestReleasePageUrl);
    expect(find.text('Update Required'), findsOneWidget);
  });
}
