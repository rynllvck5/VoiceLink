import 'package:material_ui/material_ui.dart';

import '../config/app_colors.dart';
import '../services/update_service.dart';

/// Bottom sheet with the release notes of the installed version.
///
/// The notes come from the GitHub release. The simple Markdown in the
/// release notes (headings, lists, bold, code) is shown as normal text.
class WhatsNewSheet extends StatelessWidget {
  const WhatsNewSheet({super.key, required this.notes});

  final ReleaseNotes notes;

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.sizeOf(context).height * 0.8;

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.textMuted.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.campaign_outlined,
                    color: AppColors.primary,
                    size: 26,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      "What's New in VoiceLink v${notes.version}",
                      style: const TextStyle(
                        color: AppColors.textDark,
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                        height: 1.25,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close, color: AppColors.textMuted),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Flexible(
                child: SingleChildScrollView(
                  child: _NotesBody(body: notes.body),
                ),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: const Text('Close'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NotesBody extends StatelessWidget {
  const _NotesBody({required this.body});

  final String body;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final base =
        textTheme.bodyMedium?.copyWith(color: AppColors.textDark, height: 1.45) ??
        const TextStyle(color: AppColors.textDark, height: 1.45);
    final children = <Widget>[];

    for (final rawLine in body.split('\n')) {
      final line = rawLine.trim();
      if (line.isEmpty) {
        children.add(const SizedBox(height: 8));
        continue;
      }
      if (line.startsWith('# ')) {
        // Main release title: already shown in the sheet header.
        continue;
      }
      if (line.startsWith('## ') || line.startsWith('### ')) {
        final heading = line
            .replaceFirst(RegExp(r'^#+\s*'), '')
            .replaceAll('**', '')
            .replaceAll('`', '');
        children.add(
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 6),
            child: Text(
              heading,
              style: textTheme.titleSmall?.copyWith(
                color: AppColors.textDark,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        );
        continue;
      }
      if (line.startsWith('- ') || line.startsWith('* ')) {
        children.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '•  ',
                  style: base.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Expanded(child: _richText(line.substring(2), base)),
              ],
            ),
          ),
        );
        continue;
      }
      if (RegExp(r'^\d+\.\s').hasMatch(line)) {
        children.add(Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: _richText(line, base),
        ));
        continue;
      }
      children.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: _richText(line, base),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    );
  }

  /// Shows `**bold**` as bold and removes backticks from `code`.
  static Widget _richText(String source, TextStyle base) {
    final text = source.replaceAll('`', '');
    final spans = <TextSpan>[];
    var bold = false;
    for (final part in text.split('**')) {
      if (part.isNotEmpty) {
        spans.add(
          TextSpan(
            text: part,
            style: bold ? base.copyWith(fontWeight: FontWeight.w700) : base,
          ),
        );
      }
      bold = !bold;
    }
    return Text.rich(TextSpan(children: spans));
  }
}
