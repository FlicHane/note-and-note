import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart';

import 'fluent_tokens.dart';

enum FluentSurfaceLevel { acrylic, flyout, solid }

/// Fluent 表面：
/// - [FluentSurfaceLevel.acrylic]：白 70% + 20px 模糊 + 白 30% 描边 + 双层阴影；
/// - [FluentSurfaceLevel.flyout]：白 85% + 30px 模糊 + 白 40% 描边；
/// - [FluentSurfaceLevel.solid]：实白，用于内容卡片与对话框。
class FluentSurface extends StatelessWidget {
  const FluentSurface({
    super.key,
    this.level = FluentSurfaceLevel.acrylic,
    this.radius = FluentRadius.card,
    this.padding = EdgeInsets.zero,
    this.width,
    this.constraints,
    this.border,
    this.shadows,
    this.child,
  });

  final FluentSurfaceLevel level;
  final double radius;
  final EdgeInsetsGeometry padding;
  final double? width;
  final BoxConstraints? constraints;
  final BoxBorder? border;
  final List<BoxShadow>? shadows;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final borderRadius = BorderRadius.circular(radius);
    final Color fill;
    final BoxBorder defaultBorder;
    final List<BoxShadow> defaultShadows;
    final double blur;
    switch (level) {
      case FluentSurfaceLevel.acrylic:
        fill = FluentColors.acrylicFill;
        defaultBorder = Border.all(color: FluentColors.acrylicStroke);
        defaultShadows = FluentShadows.card;
        blur = FluentBlur.acrylic;
      case FluentSurfaceLevel.flyout:
        fill = FluentColors.flyoutFill;
        defaultBorder = Border.all(color: FluentColors.flyoutStroke);
        defaultShadows = FluentShadows.flyout;
        blur = FluentBlur.flyout;
      case FluentSurfaceLevel.solid:
        fill = FluentColors.white;
        defaultBorder = Border.all(color: FluentColors.divider);
        defaultShadows = FluentShadows.card;
        blur = 0;
    }

    Widget content = DecoratedBox(
      decoration: BoxDecoration(
        color: fill,
        borderRadius: borderRadius,
        border: border ?? defaultBorder,
      ),
      child: Padding(padding: padding, child: child),
    );
    if (blur > 0) {
      content = ClipRRect(
        borderRadius: borderRadius,
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          child: content,
        ),
      );
    } else {
      content = ClipRRect(borderRadius: borderRadius, child: content);
    }
    return Container(
      width: width,
      constraints: constraints,
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: shadows ?? defaultShadows,
      ),
      child: content,
    );
  }
}

/// 悬停上浮：把内容平移 [distance] 像素，系统减少动效时瞬时切换。
class FluentLift extends StatelessWidget {
  const FluentLift({
    super.key,
    required this.lifted,
    required this.child,
    this.distance = 4,
  });

  final bool lifted;
  final Widget child;
  final double distance;

  @override
  Widget build(BuildContext context) {
    final duration = FluentMotion.of(context, FluentMotion.standard);
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: lifted ? -distance : 0),
      duration: duration,
      curve: FluentMotion.curve,
      child: child,
      builder: (context, value, child) => Transform.translate(
        offset: Offset(0, value),
        child: child,
      ),
    );
  }
}
