import 'package:flutter/cupertino.dart';

import 'fluent_interaction.dart';
import 'fluent_tokens.dart';

enum FluentButtonVariant {
  primary,
  standard,
  subtle,
  link,
  danger,
  dangerFilled,
}

/// Fluent 按钮。
///
/// 主按钮：蓝底白字、2px 圆角；hover 变深蓝，按下再加深。
/// 所有交互状态都带 2px 焦点环和 2px offset。
class FluentButton extends StatelessWidget {
  const FluentButton({
    super.key,
    required this.child,
    this.onPressed,
    this.variant = FluentButtonVariant.standard,
    this.dense = false,
    this.expand = false,
    this.semanticLabel,
  });

  final Widget child;
  final VoidCallback? onPressed;
  final FluentButtonVariant variant;
  final bool dense;
  final bool expand;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final duration = FluentMotion.of(context, FluentMotion.fast);
    final enabled = onPressed != null;
    return FluentInteractive(
      onTap: onPressed,
      semanticLabel: semanticLabel,
      ringRadius: FluentRadius.control,
      builder: (context, state) {
        final hovered = state.hovered && enabled;
        final pressed = state.pressed && enabled;
        final clearBackground = switch (variant) {
          FluentButtonVariant.subtle => FluentColors.transparentOf(
            FluentColors.subtleFill,
          ),
          FluentButtonVariant.link => FluentColors.transparentOf(
            FluentColors.primarySoft,
          ),
          FluentButtonVariant.danger => FluentColors.transparentOf(
            FluentColors.errorSoft,
          ),
          _ => FluentColors.transparent,
        };
        Color background;
        Color foreground;
        BoxBorder? border;

        if (!enabled) {
          foreground = FluentColors.textDisabled;
          if (variant == FluentButtonVariant.subtle ||
              variant == FluentButtonVariant.link ||
              variant == FluentButtonVariant.danger) {
            background = clearBackground;
          } else {
            background = variant == FluentButtonVariant.standard
                ? FluentColors.page
                : FluentColors.subtleFill;
            border = Border.all(color: FluentColors.divider);
          }
        } else {
          switch (variant) {
            case FluentButtonVariant.primary:
              background = pressed
                  ? FluentColors.primaryPressed
                  : hovered
                  ? FluentColors.primaryHover
                  : FluentColors.primary;
              foreground = FluentColors.white;
              border = Border.all(color: background);
            case FluentButtonVariant.standard:
              background = pressed
                  ? FluentColors.subtleFill
                  : hovered
                  ? FluentColors.page
                  : FluentColors.white;
              foreground = FluentColors.textPrimary;
              border = Border.all(
                color: hovered ? FluentColors.borderHover : FluentColors.border,
              );
            case FluentButtonVariant.subtle:
              background = pressed
                  ? FluentColors.divider
                  : hovered
                  ? FluentColors.subtleFill
                  : clearBackground;
              foreground = FluentColors.textPrimary;
            case FluentButtonVariant.link:
              background = hovered || pressed
                  ? FluentColors.primarySoft
                  : clearBackground;
              foreground = pressed
                  ? FluentColors.primaryPressed
                  : FluentColors.primary;
            case FluentButtonVariant.danger:
              background = hovered || pressed
                  ? FluentColors.errorSoft
                  : clearBackground;
              foreground = pressed
                  ? FluentColors.errorHover
                  : FluentColors.error;
            case FluentButtonVariant.dangerFilled:
              background = hovered || pressed
                  ? FluentColors.errorHover
                  : FluentColors.error;
              foreground = FluentColors.white;
              border = Border.all(color: background);
          }
        }

        final EdgeInsets padding;
        final double minHeight;
        final double fontSize;
        if (variant == FluentButtonVariant.link) {
          padding = const EdgeInsets.symmetric(horizontal: 8, vertical: 4);
          minHeight = dense ? 24 : 28;
          fontSize = 12;
        } else if (dense) {
          padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 6);
          minHeight = 32;
          fontSize = 13;
        } else if (variant == FluentButtonVariant.primary ||
            variant == FluentButtonVariant.dangerFilled) {
          padding = const EdgeInsets.symmetric(horizontal: 24, vertical: 10);
          minHeight = 40;
          fontSize = 14;
        } else if (variant == FluentButtonVariant.subtle) {
          padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 10);
          minHeight = 40;
          fontSize = 14;
        } else {
          padding = const EdgeInsets.symmetric(horizontal: 20, vertical: 10);
          minHeight = 40;
          fontSize = 14;
        }

        final label = DefaultTextStyle.merge(
          style: FluentType.button.copyWith(
            color: foreground,
            fontSize: fontSize,
          ),
          child: IconTheme.merge(
            data: IconThemeData(color: foreground, size: dense ? 16 : 18),
            child: child,
          ),
        );

        Widget button = AnimatedContainer(
          duration: duration,
          curve: FluentMotion.curve,
          constraints: BoxConstraints(minHeight: minHeight),
          padding: padding,
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(FluentRadius.control),
            border: border,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [Flexible(child: label)],
          ),
        );
        if (expand) {
          button = SizedBox(width: double.infinity, child: button);
        }
        return button;
      },
    );
  }
}

/// 顶栏等位置使用的图标按钮：40×40、2px 圆角、hover 浅灰填充。
class FluentIconButton extends StatelessWidget {
  const FluentIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.semanticLabel,
    this.active = false,
    this.size = 40,
    this.iconSize = 20,
    this.color,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final String? semanticLabel;
  final bool active;
  final double size;
  final double iconSize;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final duration = FluentMotion.of(context, FluentMotion.fast);
    return FluentInteractive(
      onTap: onPressed,
      semanticLabel: semanticLabel,
      ringRadius: FluentRadius.control,
      builder: (context, state) {
        final enabled = state.enabled;
        final Color iconColor = !enabled
            ? FluentColors.textDisabled
            : color != null
            ? color!
            : active
            ? FluentColors.primary
            : state.hovered
            ? FluentColors.textPrimary
            : FluentColors.textSecondary;
        final Color background = !enabled
            ? FluentColors.transparentOf(FluentColors.subtleFill)
            : active
            ? FluentColors.primarySoft
            : state.pressed
            ? FluentColors.divider
            : state.hovered
            ? FluentColors.subtleFill
            : FluentColors.transparentOf(FluentColors.subtleFill);
        return AnimatedContainer(
          duration: duration,
          curve: FluentMotion.curve,
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(FluentRadius.control),
          ),
          child: Center(
            child: Icon(icon, size: iconSize, color: iconColor),
          ),
        );
      },
    );
  }
}
