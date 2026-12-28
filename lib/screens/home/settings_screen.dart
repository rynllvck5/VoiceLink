import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../config/app_colors.dart';
import '../../config/app_config.dart';
import '../../services/feedback_mail.dart';
import '../../services/settings_service.dart';
import '../../services/share_music_activation.dart';
import '../../widgets/tiktok_icon.dart';
import 'feedback_screen.dart';

/// Settings screen: device name, speaker default, Share Music key, help, about.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    this.settingsService,
    this.shareMusicActivation,
  });

  /// Optional injection for tests.
  final SettingsService? settingsService;

  /// Optional injection for tests.
  final ShareMusicActivation? shareMusicActivation;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final SettingsService _settings =
      widget.settingsService ?? SettingsService();
  late final ShareMusicActivation _shareMusic =
      widget.shareMusicActivation ?? ShareMusicActivation();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _keyController = TextEditingController();

  bool _loaded = false;
  bool _speakerDefault = true;
  bool _shareMusicActivated = false;
  DateTime? _shareMusicActivatedAt;
  String? _supportCode;
  bool _activating = false;
  String? _keyError;
  bool _invalidatedByServer = false;
  bool _needsRevalidation = false;
  StreamSubscription<void>? _activationSub;

  @override
  void initState() {
    super.initState();
    _activationSub = ShareMusicActivation.changes.listen((_) {
      unawaited(_loadShareMusic());
    });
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
    await _loadShareMusic();
  }

  /// Refresh the Share Music part: activation, saved key and notices.
  Future<void> _loadShareMusic() async {
    final activatedAt = await _shareMusic.activatedAt();
    final supportCode = await _shareMusic.supportCode();
    final savedKey = await _shareMusic.savedKey();
    final invalidated = await _shareMusic.wasInvalidatedByServer();
    final needsRevalidation = await _shareMusic.isRevalidationDue();
    if (!mounted) {
      return;
    }
    setState(() {
      _shareMusicActivated = activatedAt != null;
      _shareMusicActivatedAt = activatedAt;
      _supportCode = supportCode;
      _invalidatedByServer = invalidated;
      _needsRevalidation = needsRevalidation;
      if (activatedAt == null && savedKey != null) {
        // Show the old key again so the user does not have to type it.
        _keyController.text = savedKey;
      } else if (activatedAt != null) {
        _keyController.clear();
      }
    });
  }

  @override
  void dispose() {
    _activationSub?.cancel();
    _nameController.dispose();
    _keyController.dispose();
    super.dispose();
  }

  Future<void> _activateKey() async {
    if (_activating) {
      return;
    }
    if (_keyController.text.trim().isEmpty) {
      setState(() => _keyError = 'Enter your key first.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _activating = true;
      _keyError = null;
    });
    final result = await _shareMusic.activate(_keyController.text);
    if (!mounted) {
      return;
    }
    setState(() {
      _activating = false;
      if (result.isActivated) {
        _shareMusicActivated = true;
        _shareMusicActivatedAt = result.activatedAt;
        _keyController.clear();
      } else {
        _keyError = _activationError(result.status);
      }
    });
    if (result.isActivated) {
      await _loadShareMusic();
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Share Music is now activated.')),
      );
    }
  }

  static String _activationError(ActivationStatus status) {
    return switch (status) {
      ActivationStatus.invalidKey =>
        'That key is not valid. Check the key and try again.',
      ActivationStatus.keyUsed =>
        'That key is already used on another phone. Send feedback to reset it.',
      ActivationStatus.offline =>
        'No internet. Connect to the internet to activate your key.',
      ActivationStatus.badTicket ||
      ActivationStatus.serverError ||
      ActivationStatus.activated =>
        'The key server did not answer correctly. Try again later.',
    };
  }

  void _openFeedback(FeedbackCategory category) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => FeedbackScreen(initialCategory: category),
      ),
    );
  }

  /// Open a social link or the email app.
  Future<void> _openLink(Uri uri) async {
    var opened = false;
    try {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } on Object {
      opened = false;
    }
    if (!opened && mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Could not open the link.')));
    }
  }

  Future<void> _openEmail() {
    return _openLink(Uri(scheme: 'mailto', path: AppConfig.feedbackEmail));
  }

  static String _formatDate(DateTime value) {
    final local = value.toLocal();
    final month = local.month.toString().padLeft(2, '0');
    final day = local.day.toString().padLeft(2, '0');
    return '${local.year}-$month-$day';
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
                  const _SectionTitle('Share Music'),
                  if (_shareMusicActivated)
                    _ActivatedCard(
                      activatedAt: _shareMusicActivatedAt,
                      supportCode: _supportCode,
                      needsRevalidation: _needsRevalidation,
                    )
                  else
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (_invalidatedByServer) ...[
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: AppColors.danger.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Icon(
                                    Icons.error_outline,
                                    color: AppColors.danger,
                                    size: 20,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Your activation key is no longer valid. '
                                      'Enter another activation key.',
                                      style: textTheme.bodyMedium?.copyWith(
                                        color: AppColors.textDark,
                                        height: 1.35,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),
                          ],
                          Text(
                            'Enter the key from the developer to turn on '
                            'Share Music on this phone.',
                            style: textTheme.bodyMedium?.copyWith(
                              color: AppColors.textDark,
                              height: 1.4,
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _keyController,
                            textCapitalization: TextCapitalization.characters,
                            autocorrect: false,
                            enableSuggestions: false,
                            textInputAction: TextInputAction.done,
                            onSubmitted: (_) => _activateKey(),
                            decoration: InputDecoration(
                              hintText: 'VL-EARLY-XXXX-XXXX-XXXX',
                              errorText: _keyError,
                              errorMaxLines: 3,
                              border: const OutlineInputBorder(
                                borderRadius: BorderRadius.all(
                                  Radius.circular(16),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          FilledButton.icon(
                            onPressed: _activating ? null : _activateKey,
                            icon: _activating
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.key_outlined),
                            label: const Text('Activate'),
                          ),
                          const SizedBox(height: 4),
                          TextButton.icon(
                            onPressed: () =>
                                _openFeedback(FeedbackCategory.keyRequest),
                            icon: const Icon(Icons.email_outlined),
                            label: const Text('Request a key'),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'One key works on one phone. After activation, '
                            'Share Music works without internet. Reinstalled? '
                            'Enter the same key again. New phone? Send '
                            'feedback to reset your key.',
                            style: textTheme.bodySmall?.copyWith(
                              color: AppColors.textMuted,
                              height: 1.4,
                            ),
                          ),
                          if (_supportCode != null) ...[
                            const SizedBox(height: 8),
                            Text(
                              'Support code: $_supportCode',
                              style: textTheme.bodySmall?.copyWith(
                                color: AppColors.textMuted,
                                height: 1.4,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.info_outline,
                        color: AppColors.textMuted,
                        size: 16,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'VoiceLink checks your key every week when online. '
                          'Open the app with internet at least once a month. '
                          'If you do not, your key can be reclaimed or revoked.',
                          style: textTheme.bodySmall?.copyWith(
                            color: AppColors.textMuted,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Divider(),
                  const SizedBox(height: 16),
                  const _SectionTitle('Connect with Me'),
                  Row(
                    children: [
                      Expanded(
                        child: _SocialButton(
                          label: 'Facebook',
                          semanticLabel: 'Open Facebook profile',
                          icon: const Icon(
                            Icons.facebook_outlined,
                            color: AppColors.textMuted,
                            size: 20,
                          ),
                          onTap: () => unawaited(
                            _openLink(Uri.parse(AppConfig.facebookUrl)),
                          ),
                        ),
                      ),
                      Expanded(
                        child: _SocialButton(
                          label: 'TikTok',
                          semanticLabel: 'Open TikTok profile',
                          icon: const TikTokIcon(
                            size: 19,
                            color: AppColors.textMuted,
                          ),
                          onTap: () => unawaited(
                            _openLink(Uri.parse(AppConfig.tiktokUrl)),
                          ),
                        ),
                      ),
                      Expanded(
                        child: _SocialButton(
                          label: 'Email',
                          semanticLabel: 'Send an email',
                          icon: const Icon(
                            Icons.mail_outline,
                            color: AppColors.textMuted,
                            size: 20,
                          ),
                          onTap: () => unawaited(_openEmail()),
                        ),
                      ),
                    ],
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
                          'Calls stay on your local network and are encrypted '
                          'by WebRTC (SRTP). No call is recorded. Calls need no '
                          'internet and no VoiceLink server.',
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

class _ActivatedCard extends StatelessWidget {
  const _ActivatedCard({
    required this.activatedAt,
    this.supportCode,
    this.needsRevalidation = false,
  });

  final DateTime? activatedAt;
  final String? supportCode;
  final bool needsRevalidation;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final date = activatedAt;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.check_circle, color: AppColors.connected),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Share Music is activated',
                  style: textTheme.titleSmall?.copyWith(
                    color: AppColors.textDark,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  date == null
                      ? 'This phone can share music in calls.'
                      : 'This phone can share music in calls. Activated on '
                            '${_SettingsScreenState._formatDate(date)}.',
                  style: textTheme.bodyMedium?.copyWith(
                    color: AppColors.textMuted,
                    height: 1.4,
                  ),
                ),
                if (supportCode != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Support code: $supportCode',
                    style: textTheme.bodySmall?.copyWith(
                      color: AppColors.textMuted,
                      height: 1.4,
                    ),
                  ),
                ],
                if (needsRevalidation) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.warning.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.info_outline,
                          color: AppColors.warning,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Please revalidate your activation key to continue '
                            'using Music Sharing.',
                            style: textTheme.bodySmall?.copyWith(
                              color: AppColors.textDark,
                              height: 1.35,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Round icon button for social media links.
class _SocialButton extends StatelessWidget {
  const _SocialButton({
    required this.label,
    required this.semanticLabel,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final String semanticLabel;
  final Widget icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semanticLabel,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              icon,
              const SizedBox(height: 6),
              Text(
                label,
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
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

