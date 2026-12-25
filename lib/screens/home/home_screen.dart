import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../config/app_colors.dart';
import '../../config/app_config.dart';
import '../../services/update_service.dart';
import '../host/host_waiting_screen.dart';
import '../join/qr_scan_screen.dart';
import 'feedback_screen.dart';
import 'how_to_use_screen.dart';
import 'settings_screen.dart';

/// Screen 1: Home.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.updateService = const UpdateService()});

  /// Optional injection for tests.
  final UpdateService updateService;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  UpdateInfo? _update;
  bool _openingUpdate = false;

  @override
  void initState() {
    super.initState();
    unawaited(_checkForUpdate());
  }

  Future<void> _checkForUpdate() async {
    final info = await widget.updateService.checkForUpdate();
    if (!mounted || info == null) {
      return;
    }
    setState(() => _update = info);
  }

  Future<void> _openUpdate() async {
    final info = _update;
    if (info == null || _openingUpdate) {
      return;
    }
    setState(() => _openingUpdate = true);
    var opened = false;
    try {
      opened = await launchUrl(
        Uri.parse(info.releaseUrl),
        mode: LaunchMode.externalApplication,
      );
    } on Object {
      opened = false;
    }
    if (!mounted) {
      return;
    }
    setState(() => _openingUpdate = false);
    if (!opened) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Open ${info.releaseUrl} in your browser to update.'),
        ),
      );
    }
  }

  void _openCreate() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const HostWaitingScreen()));
  }

  void _openJoin() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const QrScanScreen()));
  }

  void _openHowToUse() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const HowToUseScreen()));
  }

  void _openSettings() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const SettingsScreen()));
  }

  void _openFeedback() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const FeedbackScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 16),
              Center(
                child: Semantics(
                  label: 'VoiceLink logo',
                  image: true,
                  child: Container(
                    width: 88,
                    height: 88,
                    decoration: const BoxDecoration(
                      color: AppColors.primary,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.wifi_calling_3,
                      color: Colors.white,
                      size: 44,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'VoiceLink',
                textAlign: TextAlign.center,
                style: textTheme.headlineMedium?.copyWith(
                  color: AppColors.textDark,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Wi-Fi voice calls. No internet.',
                textAlign: TextAlign.center,
                style: textTheme.bodyMedium?.copyWith(
                  color: AppColors.textMuted,
                ),
              ),
              if (_update != null) ...[
                const SizedBox(height: 20),
                _UpdateCard(
                  update: _update!,
                  busy: _openingUpdate,
                  onUpdate: _openUpdate,
                ),
              ],
              const SizedBox(height: 32),
              FilledButton.icon(
                onPressed: _openCreate,
                icon: const Icon(Icons.wifi_tethering),
                label: const Text('Create Connection'),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _openJoin,
                icon: const Icon(Icons.qr_code_scanner),
                label: const Text('Join Connection'),
              ),
              const SizedBox(height: 28),
              const _NetworkInfoCard(),
              const SizedBox(height: 8),
              Center(
                child: Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 2,
                  children: [
                    _FooterAction(
                      icon: Icons.help_outline,
                      label: 'How to use',
                      onPressed: _openHowToUse,
                    ),
                    _FooterAction(
                      icon: Icons.settings_outlined,
                      label: 'Settings',
                      onPressed: _openSettings,
                    ),
                    _FooterAction(
                      icon: Icons.feedback_outlined,
                      label: 'Send feedback',
                      onPressed: _openFeedback,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Small footer link, used for How to use, Settings and Send feedback.
class _FooterAction extends StatelessWidget {
  const _FooterAction({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        minimumSize: const Size(0, 44),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
        textStyle: Theme.of(
          context,
        ).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w600),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [Icon(icon, size: 17), const SizedBox(width: 4), Text(label)],
      ),
    );
  }
}

class _UpdateCard extends StatelessWidget {
  const _UpdateCard({
    required this.update,
    required this.busy,
    required this.onUpdate,
  });

  final UpdateInfo update;
  final bool busy;
  final VoidCallback onUpdate;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.infoBackground,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.system_update, color: AppColors.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'New version ${update.version} is available',
                      style: textTheme.titleSmall?.copyWith(
                        color: AppColors.textDark,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'You have ${AppConfig.appVersion}. Open the latest '
                      'release and install the new APK.',
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.textDark,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: busy ? null : onUpdate,
            icon: const Icon(Icons.download),
            label: Text(busy ? 'Opening…' : 'Update'),
          ),
        ],
      ),
    );
  }
}

class _NetworkInfoCard extends StatelessWidget {
  const _NetworkInfoCard();

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.infoBackground,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.wifi, color: AppColors.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Both phones must be on the same Wi-Fi or hotspot. '
              'The internet is not needed.',
              style: textTheme.bodyMedium?.copyWith(color: AppColors.textDark),
            ),
          ),
        ],
      ),
    );
  }
}
