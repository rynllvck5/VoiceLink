import 'package:material_ui/material_ui.dart';

import '../../config/app_colors.dart';

/// How the two phones are connected to each other.
enum ConnectionMethod {
  hotspot(
    label: 'Phone hotspot',
    icon: Icons.wifi_tethering,
    summary: 'One phone shares its hotspot. The other phone connects to it.',
  ),
  sameWifi(
    label: 'Same Wi-Fi network',
    icon: Icons.wifi,
    summary: 'Both phones connect to the same Wi-Fi router.',
  );

  const ConnectionMethod({
    required this.label,
    required this.icon,
    required this.summary,
  });

  final String label;
  final IconData icon;
  final String summary;

  List<String> get steps => switch (this) {
    ConnectionMethod.hotspot => const [
      '1. On phone 1: open Settings, then turn on the Wi-Fi hotspot. '
          'Set a password.',
      '2. On phone 2: open Wi-Fi settings and connect to the hotspot '
          'name of phone 1. Enter the password.',
      '3. On phone 1: open VoiceLink and tap Create Connection. Allow '
          'microphone access. A QR code is shown.',
      '4. On phone 2: tap Join Connection. Allow camera and microphone '
          'access. Scan the QR code on phone 1.',
      '5. The call starts. Keep both phones close and keep the hotspot '
          'on. Tap End call to stop the call.',
    ],
    ConnectionMethod.sameWifi => const [
      '1. Connect phone 1 and phone 2 to the same Wi-Fi network.',
      '2. On phone 1: open VoiceLink and tap Create Connection. Allow '
          'microphone access. A QR code is shown.',
      '3. On phone 2: tap Join Connection. Allow camera and microphone '
          'access. Scan the QR code on phone 1.',
      '4. The call starts. Keep both phones on the same Wi-Fi network. '
          'Tap End call to stop the call.',
    ],
  };

  String get note => switch (this) {
    ConnectionMethod.hotspot =>
      'The internet is not needed. If the hotspot has no internet, the '
          'call still works. Keep the hotspot on during the call.',
    ConnectionMethod.sameWifi =>
      'The internet is not needed. Some Wi-Fi routers block phone-to-phone '
          'traffic (called client isolation). If the call does not connect, '
          'use a phone hotspot instead.',
  };
}

/// Screen: How to use VoiceLink.
///
/// First the user picks how the phones are connected (hotspot or same
/// Wi-Fi). Then the screen shows the steps to connect and to start the call.
class HowToUseScreen extends StatefulWidget {
  const HowToUseScreen({super.key, this.initialMethod});

  /// Optional method to show right away. When null, the user picks one.
  final ConnectionMethod? initialMethod;

  @override
  State<HowToUseScreen> createState() => _HowToUseScreenState();
}

class _HowToUseScreenState extends State<HowToUseScreen> {
  late ConnectionMethod? _method = widget.initialMethod;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('How to use')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          children: _method == null
              ? _buildChooser(textTheme)
              : _buildInstructions(textTheme, _method!),
        ),
      ),
    );
  }

  List<Widget> _buildChooser(TextTheme textTheme) {
    return [
      Text(
        'How do you want to connect the two phones?',
        style: textTheme.titleLarge?.copyWith(
          color: AppColors.textDark,
          fontWeight: FontWeight.w700,
        ),
      ),
      const SizedBox(height: 8),
      Text(
        'Tap one way to see the steps to connect and to make a call.',
        style: textTheme.bodyMedium?.copyWith(color: AppColors.textMuted),
      ),
      const SizedBox(height: 20),
      for (final method in ConnectionMethod.values) ...[
        _MethodCard(
          method: method,
          onTap: () => setState(() => _method = method),
        ),
        const SizedBox(height: 12),
      ],
    ];
  }

  List<Widget> _buildInstructions(TextTheme textTheme, ConnectionMethod method) {
    return [
      Row(
        children: [
          Icon(method.icon, color: AppColors.primary, size: 28),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              method.label,
              style: textTheme.titleLarge?.copyWith(
                color: AppColors.textDark,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 6),
      Text(
        method.summary,
        style: textTheme.bodyMedium?.copyWith(color: AppColors.textMuted),
      ),
      const SizedBox(height: 16),
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Steps',
              style: textTheme.titleMedium?.copyWith(
                color: AppColors.textDark,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            for (final step in method.steps) ...[
              Text(
                step,
                style: textTheme.bodyMedium?.copyWith(
                  color: AppColors.textDark,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 10),
            ],
          ],
        ),
      ),
      const SizedBox(height: 12),
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.infoBackground,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.info_outline, color: AppColors.primary, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                method.note,
                style: textTheme.bodySmall?.copyWith(
                  color: AppColors.textDark,
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 20),
      OutlinedButton.icon(
        onPressed: () => setState(() => _method = null),
        icon: const Icon(Icons.swap_horiz),
        label: const Text('Choose another way'),
      ),
    ];
  }
}

class _MethodCard extends StatelessWidget {
  const _MethodCard({required this.method, required this.onTap});

  final ConnectionMethod method;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: const BoxDecoration(
                  color: AppColors.infoBackground,
                  shape: BoxShape.circle,
                ),
                child: Icon(method.icon, color: AppColors.primary),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      method.label,
                      style: textTheme.titleMedium?.copyWith(
                        color: AppColors.textDark,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      method.summary,
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.textMuted,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Icon(Icons.chevron_right, color: AppColors.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}
