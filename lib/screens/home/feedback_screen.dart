import 'dart:io' show Platform;

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../config/app_colors.dart';
import '../../config/app_config.dart';
import '../../services/feedback_mail.dart';

/// Screen: send a suggestion or a problem report to the developer by email.
class FeedbackScreen extends StatefulWidget {
  const FeedbackScreen({
    super.key,
    this.launchEmail,
    this.initialCategory = FeedbackCategory.suggestion,
  });

  /// Optional injection for tests.
  final Future<bool> Function(Uri uri)? launchEmail;

  /// Category selected when the screen opens.
  final FeedbackCategory initialCategory;

  /// Prefilled message for a Share Music key request.
  static const String keyRequestTemplate =
      'Hi, I want to request a Share Music key for my phone.';

  @override
  State<FeedbackScreen> createState() => _FeedbackScreenState();
}

class _FeedbackScreenState extends State<FeedbackScreen> {
  final TextEditingController _messageController = TextEditingController();
  late FeedbackCategory _category;
  bool _includeInfo = true;
  bool _triedSend = false;
  bool _sending = false;
  bool _templateActive = false;

  @override
  void initState() {
    super.initState();
    _category = widget.initialCategory;
    if (_category == FeedbackCategory.keyRequest) {
      _messageController.text = FeedbackScreen.keyRequestTemplate;
      _templateActive = true;
    }
  }

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  String _deviceInfo() {
    return 'App: VoiceLink ${FeedbackMail.appVersion}\n'
        'System: ${Platform.operatingSystem} '
        '${Platform.operatingSystemVersion}';
  }

  Future<void> _send() async {
    final message = _messageController.text.trim();
    if (message.isEmpty) {
      setState(() => _triedSend = true);
      return;
    }
    final uri = FeedbackMail.buildUri(
      to: AppConfig.feedbackEmail,
      category: _category,
      message: message,
      info: _includeInfo ? _deviceInfo() : null,
    );
    setState(() => _sending = true);
    var opened = false;
    try {
      final launch = widget.launchEmail ??
          (Uri uri) => launchUrl(uri, mode: LaunchMode.externalApplication);
      opened = await launch(uri);
    } on Object {
      opened = false;
    }
    if (!mounted) {
      return;
    }
    setState(() => _sending = false);
    if (opened) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Your email app is open. Send the message there.'),
        ),
      );
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('No email app found'),
        content: Text(
          'Install an email app, or write to ${AppConfig.feedbackEmail} '
          'from your email account.',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final showEmptyError =
        _triedSend && _messageController.text.trim().isEmpty;

    return Scaffold(
      appBar: AppBar(title: const Text('Send feedback')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          children: [
            Text(
              'Tell us what you want, what did not work, or any other '
              'message for the developer.',
              style: textTheme.bodyMedium?.copyWith(color: AppColors.textMuted),
            ),
            const SizedBox(height: 20),
            Text(
              'What is it about?',
              style: textTheme.titleMedium?.copyWith(
                color: AppColors.textDark,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final category in FeedbackCategory.values)
                  ChoiceChip(
                    label: Text(category.label),
                    selected: _category == category,
                    onSelected: (_) => setState(() => _category = category),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _messageController,
              minLines: 5,
              maxLines: 8,
              maxLength: 1500,
              textCapitalization: TextCapitalization.sentences,
              onTap: () {
                // The first tap removes the template so the user can type.
                if (_templateActive) {
                  _templateActive = false;
                  _messageController.clear();
                }
              },
              onChanged: (_) {
                if (_triedSend) {
                  setState(() {});
                }
              },
              decoration: InputDecoration(
                hintText: 'Write your message',
                errorText: showEmptyError
                    ? 'Please write a message first.'
                    : null,
                border: const OutlineInputBorder(
                  borderRadius: BorderRadius.all(Radius.circular(16)),
                ),
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Include app and phone info'),
              subtitle: const Text(
                'Adds the app version and phone system. No personal data.',
              ),
              value: _includeInfo,
              onChanged: (value) => setState(() => _includeInfo = value),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _sending ? null : _send,
              icon: const Icon(Icons.email_outlined),
              label: const Text('Send'),
            ),
            const SizedBox(height: 12),
            Text(
              'The message opens in your email app. Send it to '
              '${AppConfig.feedbackEmail}.',
              style: textTheme.bodySmall?.copyWith(color: AppColors.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}
