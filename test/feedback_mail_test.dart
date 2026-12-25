import 'package:flutter_test/flutter_test.dart';
import 'package:offline_voice/services/feedback_mail.dart';

void main() {
  group('FeedbackMail.buildUri', () {
    test('builds a mailto link with subject and body', () {
      final uri = FeedbackMail.buildUri(
        to: 'dev@example.com',
        category: FeedbackCategory.problem,
        message: '  The call stops after 1 minute.  ',
      );
      expect(uri.scheme, 'mailto');
      expect(uri.path, 'dev@example.com');
      final query = uri.query;
      expect(query, contains('subject=VoiceLink%20feedback%3A%20Problem'));
      expect(query, contains('body=The%20call%20stops%20after%201%20minute.'));
      expect(query, isNot(contains('+')));
    });

    test('appends phone info after a divider', () {
      final uri = FeedbackMail.buildUri(
        to: 'dev@example.com',
        category: FeedbackCategory.suggestion,
        message: 'Add a dark theme',
        info: 'App: VoiceLink 1.0.0',
      );
      expect(
        uri.query,
        contains(
          'body=Add%20a%20dark%20theme%0A%0A---%0AApp%3A%20VoiceLink%201.0.0',
        ),
      );
    });

    test('ignores empty info', () {
      final uri = FeedbackMail.buildUri(
        to: 'dev@example.com',
        category: FeedbackCategory.other,
        message: 'Hello',
        info: '   ',
      );
      expect(uri.query, 'subject=VoiceLink%20feedback%3A%20Other&body=Hello');
    });
  });

  test('category labels are readable', () {
    expect(FeedbackCategory.values.map((c) => c.label), [
      'Suggestion',
      'Problem',
      'Share Music key',
      'Other',
    ]);
  });

  test('key request uses its own subject', () {
    final uri = FeedbackMail.buildUri(
      to: 'dev@example.com',
      category: FeedbackCategory.keyRequest,
      message: 'I would like a Share Music key.',
    );
    expect(uri.query, contains('subject=VoiceLink%20feedback%3A%20Share%20Music%20key'));
  });
}
