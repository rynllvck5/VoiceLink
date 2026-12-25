import '../config/app_config.dart';

/// Which kind of message the user sends.
enum FeedbackCategory {
  suggestion('Suggestion'),
  problem('Problem'),
  keyRequest('Share Music key'),
  other('Other');

  const FeedbackCategory(this.label);

  final String label;
}

/// Builds the email link for user feedback.
abstract final class FeedbackMail {
  /// Shown in the message details and in Settings > About.
  static const String appVersion = AppConfig.appVersion;

  /// Build a `mailto:` link with the category in the subject and the message
  /// plus optional phone details in the body.
  static Uri buildUri({
    required String to,
    required FeedbackCategory category,
    required String message,
    String? info,
  }) {
    final buffer = StringBuffer(message.trim());
    final details = info?.trim() ?? '';
    if (details.isNotEmpty) {
      buffer
        ..write('\n\n---\n')
        ..write(details);
    }
    final subject = Uri.encodeComponent(
      'VoiceLink feedback: ${category.label}',
    );
    final body = Uri.encodeComponent(buffer.toString());
    return Uri(
      scheme: 'mailto',
      path: to,
      query: 'subject=$subject&body=$body',
    );
  }
}
