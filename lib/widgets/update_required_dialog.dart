import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/app_colors.dart';
import '../config/app_config.dart';

/// Mandatory update notice.
///
/// The user cannot close this dialog. The only action opens the latest
/// release page in the browser. The update check runs again when the app
/// comes back to the front.
class UpdateRequiredDialog extends StatefulWidget {
  const UpdateRequiredDialog({super.key, this.openUrl});

  /// Optional injection for tests.
  final Future<bool> Function(Uri uri)? openUrl;

  static const String title = 'Update Required';

  static const String message =
      'A new version of VoiceLink is available! Please update the '
      'application to the latest version to continue using it and enjoy '
      'the latest improvements and features.';

  @override
  State<UpdateRequiredDialog> createState() => _UpdateRequiredDialogState();
}

class _UpdateRequiredDialogState extends State<UpdateRequiredDialog> {
  bool _opening = false;
  bool _failed = false;

  Future<void> _openUpdate() async {
    if (_opening) {
      return;
    }
    setState(() {
      _opening = true;
      _failed = false;
    });
    var opened = false;
    try {
      final launch = widget.openUrl ??
          (Uri uri) => launchUrl(uri, mode: LaunchMode.externalApplication);
      opened = await launch(Uri.parse(AppConfig.latestReleasePageUrl));
    } on Object {
      opened = false;
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _opening = false;
      _failed = !opened;
    });
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Dialog(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 28),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.system_update,
                    color: AppColors.primary,
                    size: 26,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                UpdateRequiredDialog.title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppColors.textDark,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                UpdateRequiredDialog.message,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 15,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: _opening ? null : _openUpdate,
                icon: _opening
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.download),
                label: Text(_opening ? 'Opening…' : 'Update Now'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  textStyle: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              if (_failed) ...[
                const SizedBox(height: 12),
                Text(
                  'Could not open the browser. Open '
                  '${AppConfig.latestReleasePageUrl} in your browser.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppColors.danger,
                    fontSize: 13,
                    height: 1.35,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
