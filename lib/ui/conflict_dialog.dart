import 'package:flutter/cupertino.dart';

import '../data/sync_types.dart';
import 'fluent/fluent_button.dart';
import 'fluent/fluent_dialog.dart';

enum ConflictDialogChoice { keepLocal, useRemote, merge }

Future<ConflictDialogChoice?> showConflictDialog(
  BuildContext context,
  CardConflict conflict,
) {
  return showCupertinoDialog<ConflictDialogChoice>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) {
      final summary = _cardSummary(conflict.localText);
      return PopScope(
        canPop: false,
        child: FluentDialog(
          title: '发现同步冲突',
          content: Text(
            '这张卡片在两台设备上都被修改了。\n\n“$summary”\n\n请选择保留哪一份，或者把两份合并。',
          ),
          actions: [
            FluentButton(
              key: const ValueKey('conflict-keep-local'),
              variant: FluentButtonVariant.primary,
              dense: true,
              onPressed: () => Navigator.of(
                dialogContext,
              ).pop(ConflictDialogChoice.keepLocal),
              child: const Text('保留本机版本'),
            ),
            FluentButton(
              key: const ValueKey('conflict-use-remote'),
              dense: true,
              onPressed: () => Navigator.of(
                dialogContext,
              ).pop(ConflictDialogChoice.useRemote),
              child: const Text('使用对方版本'),
            ),
            FluentButton(
              key: const ValueKey('conflict-merge'),
              dense: true,
              onPressed: () =>
                  Navigator.of(dialogContext).pop(ConflictDialogChoice.merge),
              child: const Text('合并两份'),
            ),
          ],
        ),
      );
    },
  );
}

String _cardSummary(String rawCard) {
  final separator = rawCard.indexOf('\n---\n');
  if (separator < 0) {
    return '（无法读取卡片正文）';
  }
  final body = rawCard.substring(separator + 5).trim();
  if (body.isEmpty) {
    return '（空白卡片）';
  }
  final firstLine = body.split('\n').first;
  return firstLine.length > 42 ? '${firstLine.substring(0, 42)}…' : firstLine;
}
