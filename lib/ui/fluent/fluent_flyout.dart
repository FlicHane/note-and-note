import 'package:flutter/cupertino.dart';

import 'fluent_interaction.dart';
import 'fluent_surface.dart';
import 'fluent_tokens.dart';

/// 浮层容器：白 85% + 30px 模糊、8px 圆角、8px 内边距。
class FluentFlyout extends StatelessWidget {
  const FluentFlyout({
    super.key,
    required this.child,
    this.width,
    this.padding = const EdgeInsets.all(FluentSpacing.sm),
    this.constraints,
    this.shadows,
  });

  final Widget child;
  final double? width;
  final EdgeInsetsGeometry padding;
  final BoxConstraints? constraints;
  final List<BoxShadow>? shadows;

  @override
  Widget build(BuildContext context) {
    return FluentSurface(
      level: FluentSurfaceLevel.flyout,
      radius: FluentRadius.card,
      width: width,
      padding: padding,
      constraints: constraints,
      shadows: shadows,
      child: child,
    );
  }
}

/// 浮层里的菜单项：高 36、4px 圆角；hover 白 50% 填充并出现左侧 3px 指示条。
class FluentMenuItem extends StatelessWidget {
  const FluentMenuItem({
    super.key,
    required this.child,
    required this.onPressed,
    this.height = 36,
    this.padding = const EdgeInsets.symmetric(horizontal: 12),
    this.danger = false,
    this.radius = FluentRadius.menuItem,
    this.semanticLabel,
  });

  final Widget child;
  final VoidCallback? onPressed;
  final double? height;
  final EdgeInsetsGeometry padding;
  final bool danger;
  final double radius;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final duration = FluentMotion.of(context, FluentMotion.fast);
    final enabled = onPressed != null;
    return FluentInteractive(
      onTap: onPressed,
      semanticLabel: semanticLabel,
      ringRadius: radius,
      builder: (context, state) {
        final active =
            (state.hovered || state.focused || state.pressed) && enabled;
        final Color foreground = !enabled
            ? FluentColors.textDisabled
            : danger
            ? FluentColors.error
            : FluentColors.textPrimary;
        final Color indicator = danger
            ? FluentColors.error
            : FluentColors.primary;
        return AnimatedContainer(
          duration: duration,
          curve: FluentMotion.curve,
          height: height,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: state.pressed && enabled
                ? FluentColors.subtleFill
                : active
                ? FluentColors.hoverWhite
                : FluentColors.transparentOf(FluentColors.hoverWhite),
            borderRadius: BorderRadius.circular(radius),
          ),
          child: Stack(
            alignment: Alignment.centerLeft,
            children: [
              Padding(
                padding: padding,
                child: DefaultTextStyle.merge(
                  style: FluentType.body.copyWith(color: foreground),
                  child: IconTheme.merge(
                    data: IconThemeData(color: foreground, size: 16),
                    child: child,
                  ),
                ),
              ),
              Positioned(
                left: 0,
                top: 6,
                bottom: 6,
                width: 3,
                child: AnimatedOpacity(
                  opacity: active ? 1 : 0,
                  duration: duration,
                  curve: FluentMotion.curve,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: indicator,
                      borderRadius: BorderRadius.circular(1.5),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class FluentMenuDivider extends StatelessWidget {
  const FluentMenuDivider({super.key});

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 4),
      child: SizedBox(
        height: 1,
        child: ColoredBox(color: FluentColors.divider),
      ),
    );
  }
}
