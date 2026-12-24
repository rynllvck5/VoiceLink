import 'package:material_ui/material_ui.dart';

import '../../config/app_colors.dart';
import '../host/host_waiting_screen.dart';
import '../join/qr_scan_screen.dart';
import 'feedback_screen.dart';
import 'settings_screen.dart';

/// Screen 1: Home.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  void _openCreate(BuildContext context) {
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const HostWaitingScreen()));
  }

  void _openJoin(BuildContext context) {
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const QrScanScreen()));
  }

  void _openSettings(BuildContext context) {
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const SettingsScreen()));
  }

  void _openFeedback(BuildContext context) {
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const FeedbackScreen()));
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
              const SizedBox(height: 32),
              FilledButton.icon(
                onPressed: () => _openCreate(context),
                icon: const Icon(Icons.wifi_tethering),
                label: const Text('Create Connection'),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => _openJoin(context),
                icon: const Icon(Icons.qr_code_scanner),
                label: const Text('Join Connection'),
              ),
              const SizedBox(height: 28),
              const _NetworkInfoCard(),
              const SizedBox(height: 8),
              Center(
                child: Wrap(
                  alignment: WrapAlignment.center,
                  children: [
                    TextButton.icon(
                      onPressed: () => _openSettings(context),
                      icon: const Icon(Icons.settings_outlined),
                      label: const Text('Settings'),
                    ),
                    TextButton.icon(
                      onPressed: () => _openFeedback(context),
                      icon: const Icon(Icons.feedback_outlined),
                      label: const Text('Send feedback'),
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
