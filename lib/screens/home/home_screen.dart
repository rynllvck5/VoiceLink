import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../config/app_colors.dart';
import '../../services/update_service.dart';
import '../../services/whats_new_service.dart';
import '../../widgets/whats_new_sheet.dart';
import '../host/host_waiting_screen.dart';
import '../join/qr_scan_screen.dart';
import 'feedback_screen.dart';
import 'how_to_use_screen.dart';
import 'settings_screen.dart';

/// Screen 1: Home.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.whatsNewService});

  /// Optional injection for tests.
  final WhatsNewService? whatsNewService;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final WhatsNewService _whatsNew =
      widget.whatsNewService ?? WhatsNewService();
  ReleaseNotes? _notes;
  bool _whatsNewUnread = false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadWhatsNew());
  }

  Future<void> _loadWhatsNew() async {
    final notes = await _whatsNew.load();
    if (!mounted) {
      return;
    }
    final unread = notes == null
        ? false
        : await _whatsNew.isUnread(notes.version);
    if (!mounted) {
      return;
    }
    setState(() {
      _notes = notes;
      _whatsNewUnread = unread;
    });
  }

  Future<void> _openWhatsNew() async {
    var notes = _notes;
    if (notes == null) {
      notes = await _whatsNew.load();
      if (!mounted) {
        return;
      }
      if (notes == null) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text(
                "No What's New notes for this version yet. "
                'Connect to the internet and try again.',
              ),
            ),
          );
        return;
      }
      setState(() => _notes = notes);
    }
    final current = notes;
    await _whatsNew.markViewed(current.version);
    if (mounted && _whatsNewUnread) {
      setState(() => _whatsNewUnread = false);
    }
    if (!mounted) {
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => WhatsNewSheet(notes: current),
    );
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
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: Alignment.topRight,
                child: _WhatsNewButton(
                  unread: _whatsNewUnread,
                  onTap: () => unawaited(_openWhatsNew()),
                ),
              ),
              const SizedBox(height: 4),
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

/// Bell button at the top of Home: opens the What's New notes for the
/// installed version. A red dot shows when the notes were not viewed yet.
class _WhatsNewButton extends StatelessWidget {
  const _WhatsNewButton({required this.unread, required this.onTap});

  final bool unread;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final label = unread
        ? "What's New: new notes to read"
        : "What's New";
    return Semantics(
      button: true,
      label: label,
      child: IconButton(
        onPressed: onTap,
        tooltip: "What's New",
        padding: const EdgeInsets.all(6),
        constraints: const BoxConstraints.tightFor(width: 38, height: 38),
        style: IconButton.styleFrom(
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        icon: Stack(
          clipBehavior: Clip.none,
          children: [
            const Icon(
              Icons.notifications_outlined,
              color: AppColors.textDark,
              size: 22,
            ),
            if (unread)
              Positioned(
                top: -1,
                right: -2,
                child: Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(
                    color: AppColors.danger,
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.background, width: 1.5),
                  ),
                ),
              ),
          ],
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
