import 'package:flutter/cupertino.dart';

import 'fluent_tokens.dart';

/// 2px 焦点环 + 2px offset。
///
/// 画在组件边界之外，不参与布局，因此出现和消失都不会挤动界面。
class FluentFocusRing extends StatelessWidget {
  const FluentFocusRing({
    super.key,
    required this.visible,
    required this.radius,
    required this.child,
  });

  final bool visible;
  final double radius;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      foregroundPainter: visible
          ? _FluentFocusRingPainter(radius: radius)
          : null,
      child: child,
    );
  }
}

class _FluentFocusRingPainter extends CustomPainter {
  const _FluentFocusRingPainter({required this.radius});

  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    final gapPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = FluentColors.white;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        bounds.inflate(2),
        Radius.circular(radius + 2),
      ),
      gapPaint,
    );
    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = FluentColors.primary;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        bounds.inflate(4),
        Radius.circular(radius + 4),
      ),
      ringPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _FluentFocusRingPainter oldDelegate) =>
      oldDelegate.radius != radius;
}
