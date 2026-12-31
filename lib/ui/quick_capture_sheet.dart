import 'package:flutter/cupertino.dart';

import 'fluent/fluent_button.dart';
import 'fluent/fluent_flyout.dart';
import 'fluent/fluent_input.dart';
import 'fluent/fluent_tokens.dart';

Future<String?> showQuickCaptureSheet(BuildContext context) {
  return showCupertinoModalPopup<String>(
    context: context,
    barrierDismissible: true,
    builder: (sheetContext) => _QuickCaptureSheet(),
  );
}

class _QuickCaptureSheet extends StatefulWidget {
  @override
  State<_QuickCaptureSheet> createState() => _QuickCaptureSheetState();
}

class _QuickCaptureSheetState extends State<_QuickCaptureSheet> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _save() {
    final text = _controller.text;
    Navigator.of(context).pop(text.trim().isEmpty ? null : text);
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    final width = MediaQuery.of(context).size.width.clamp(320.0, 560.0) - 32;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, bottom + 16),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: FluentFlyout(
          width: width,
          padding: const EdgeInsets.all(FluentSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FluentInput(
                fieldKey: const ValueKey('quick-capture-field'),
                controller: _controller,
                focusNode: _focusNode,
                autofocus: true,
                minLines: 3,
                maxLines: 6,
                showFocusRing: false,
              ),
              const SizedBox(height: FluentSpacing.md),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  FluentButton(
                    key: const ValueKey('quick-capture-cancel'),
                    variant: FluentButtonVariant.subtle,
                    dense: true,
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('取消'),
                  ),
                  const SizedBox(width: FluentSpacing.sm),
                  FluentButton(
                    key: const ValueKey('quick-capture-save'),
                    variant: FluentButtonVariant.primary,
                    dense: true,
                    onPressed: _save,
                    child: const Text('保存'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
