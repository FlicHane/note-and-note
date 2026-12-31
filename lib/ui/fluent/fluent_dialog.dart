import 'package:flutter/cupertino.dart';

import 'fluent_surface.dart';
import 'fluent_tokens.dart';

/// Fluent 对话框：实白表面、8px 圆角、24px 内边距，操作按钮靠右。
class FluentDialog extends StatelessWidget {
  const FluentDialog({
    super.key,
    required this.title,
    required this.content,
    required this.actions,
    this.maxWidth = 440,
  });

  final String title;
  final Widget content;
  final List<Widget> actions;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(FluentSpacing.xl),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: FluentSurface(
            level: FluentSurfaceLevel.solid,
            radius: FluentRadius.card,
            padding: const EdgeInsets.all(FluentSpacing.xl),
            shadows: FluentShadows.flyout,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  title,
                  style: FluentType.subheading.copyWith(
                    color: FluentColors.textPrimary,
                  ),
                ),
                const SizedBox(height: FluentSpacing.md),
                DefaultTextStyle.merge(
                  style: FluentType.body.copyWith(
                    color: FluentColors.textSecondary,
                  ),
                  child: content,
                ),
                const SizedBox(height: FluentSpacing.xl),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: FluentSpacing.sm,
                  runSpacing: FluentSpacing.sm,
                  children: actions,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
