import 'package:material_ui/material_ui.dart';

import '../../config/app_colors.dart';
import '../../config/app_config.dart';
import '../../services/settings_service.dart';
import 'feedback_screen.dart';

/// Settings screen: device name, speaker default, help, about.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, this.settingsService});

  /// Optional injection for tests.
  final SettingsService? settingsService;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final SettingsService _settings =
      widget.settingsService ?? SettingsService();
  final TextEditingController _nameController = TextEditingController();

  bool _loaded = false;
  bool _speakerDefault = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final name = await _settings.getDeviceName();
    final speaker = await _settings.getSpeakerDefault();
    if (!mounted) {
      return;
    }
    setState(() {
      _nameController.text = name;
      _speakerDefault = speaker;
      _loaded = true;
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _onSpeakerChanged(bool value) async {
    setState(() => _speakerDefault = value);
    await _settings.setSpeakerDefault(value);
  }

  Future<void> _onDeviceNameChanged(String value) async {
    await _settings.setDeviceName(value);
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: SafeArea(
        child: !_loaded
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                children: [
                  const _SectionTitle('Device name'),
                  TextField(
                    controller: _nameController,
                    maxLength: 30,
                    textInputAction: TextInputAction.done,
                    onChanged: _onDeviceNameChanged,
                    decoration: const InputDecoration(
                      hintText: SettingsService.defaultDeviceName,
                      helperText: 'Shown to the other phone during a call.',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.all(Radius.circular(16)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Speaker on by default'),
                    subtitle: const Text(
                      'New calls start with the speaker on.',
                    ),
                    value: _speakerDefault,
                    onChanged: _onSpeakerChanged,
                  ),
                  const SizedBox(height: 16),
                  const Divider(),
                  const SizedBox(height: 16),
                  const _SectionTitle('How to connect'),
                  const _HelpCard(
                    steps: [
                      '1. Turn on the hotspot on one phone, or connect both '
                          'phones to the same Wi-Fi router.',
                      '2. Connect the second phone to that hotspot or router.',
                      '3. Phone 1: tap Create Connection. Phone 2: tap Join '
                          'Connection and scan the QR code.',
                      '4. Keep both phones on the same network during the call.',
                    ],
                    note:
                        'The internet is not needed. Some Wi-Fi routers block '
                        'phone-to-phone traffic (called client isolation). If '
                        'that happens, use a phone hotspot instead.',
                  ),
                  const SizedBox(height: 16),
                  const Divider(),
                  const SizedBox(height: 16),
                  const _SectionTitle('Feedback'),
                  Container(
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: ListTile(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      leading: const Icon(
                        Icons.feedback_outlined,
                        color: AppColors.primary,
                      ),
                      title: const Text('Send feedback'),
                      subtitle: const Text(
                        'Send a suggestion or report a problem.',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const FeedbackScreen(),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Divider(),
                  const SizedBox(height: 16),
                  const _SectionTitle('About'),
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
                          '${AppConfig.appName} ${AppConfig.appVersion}',
                          style: textTheme.titleSmall?.copyWith(
                            color: AppColors.textDark,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'No internet. No servers. Calls stay on your local '
                          'network and are encrypted by WebRTC (SRTP). '
                          'No call is recorded.',
                          style: textTheme.bodyMedium?.copyWith(
                            color: AppColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: Theme.of(context).textTheme.titleMedium
            ?.copyWith(color: AppColors.textDark, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class _HelpCard extends StatelessWidget {
  const _HelpCard({required this.steps, required this.note});

  final List<String> steps;
  final String note;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final step in steps) ...[
            Text(
              step,
              style: textTheme.bodyMedium?.copyWith(
                color: AppColors.textDark,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 10),
          ],
          Text(
            note,
            style: textTheme.bodySmall?.copyWith(
              color: AppColors.textMuted,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}
