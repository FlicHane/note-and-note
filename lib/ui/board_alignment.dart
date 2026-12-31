import 'dart:math' as math;

import 'package:flutter/cupertino.dart';

import 'app_palette.dart';

enum AlignmentGuideAxis { vertical, horizontal }

class AlignmentGuide {
  const AlignmentGuide({
    required this.axis,
    required this.value,
    required this.start,
    required this.end,
  });

  final AlignmentGuideAxis axis;
  final double value;
  final double start;
  final double end;
}

class BoardAlignment {
  const BoardAlignment({this.dx, this.dy, this.guides = const []});

  static const BoardAlignment none = BoardAlignment();

  final double? dx;
  final double? dy;
  final List<AlignmentGuide> guides;

  bool get hasGuides => guides.isNotEmpty;

  static BoardAlignment compute({
    required Rect dragged,
    required List<Rect> others,
    required double threshold,
    required double guidePadding,
  }) {
    if (others.isEmpty) {
      return none;
    }

    ({double delta, double value})? bestX;
    ({double delta, double value})? bestY;

    void considerX(double draggedAnchor, double otherAnchor) {
      final delta = otherAnchor - draggedAnchor;
      if (delta.abs() > threshold) {
        return;
      }
      if (bestX == null || delta.abs() < bestX!.delta.abs()) {
        bestX = (delta: delta, value: otherAnchor);
      }
    }

    void considerY(double draggedAnchor, double otherAnchor) {
      final delta = otherAnchor - draggedAnchor;
      if (delta.abs() > threshold) {
        return;
      }
      if (bestY == null || delta.abs() < bestY!.delta.abs()) {
        bestY = (delta: delta, value: otherAnchor);
      }
    }

    for (final other in others) {
      considerX(dragged.left, other.left);
      considerX(dragged.center.dx, other.center.dx);
      considerX(dragged.right, other.right);
      considerX(dragged.left, other.right);
      considerX(dragged.right, other.left);

      considerY(dragged.top, other.top);
      considerY(dragged.center.dy, other.center.dy);
      considerY(dragged.bottom, other.bottom);
      considerY(dragged.top, other.bottom);
      considerY(dragged.bottom, other.top);
    }

    final guides = <AlignmentGuide>[];
    final snappedX = bestX == null ? null : dragged.left + bestX!.delta;
    if (bestX != null && snappedX != null) {
      var minY = dragged.top;
      var maxY = dragged.bottom;
      for (final other in others) {
        if (_matchesX(other, snappedX)) {
          minY = math.min(minY, other.top);
          maxY = math.max(maxY, other.bottom);
        }
      }
      guides.add(
        AlignmentGuide(
          axis: AlignmentGuideAxis.vertical,
          value: snappedX,
          start: minY - guidePadding,
          end: maxY + guidePadding,
        ),
      );
    }

    final snappedY = bestY == null ? null : dragged.top + bestY!.delta;
    if (bestY != null && snappedY != null) {
      var minX = dragged.left;
      var maxX = dragged.right;
      for (final other in others) {
        if (_matchesY(other, snappedY)) {
          minX = math.min(minX, other.left);
          maxX = math.max(maxX, other.right);
        }
      }
      guides.add(
        AlignmentGuide(
          axis: AlignmentGuideAxis.horizontal,
          value: snappedY,
          start: minX - guidePadding,
          end: maxX + guidePadding,
        ),
      );
    }

    return BoardAlignment(
      dx: bestX?.delta,
      dy: bestY?.delta,
      guides: List<AlignmentGuide>.unmodifiable(guides),
    );
  }

  static bool _matchesX(Rect rect, double x) {
    const epsilon = 0.5;
    return (rect.left - x).abs() <= epsilon ||
        (rect.center.dx - x).abs() <= epsilon ||
        (rect.right - x).abs() <= epsilon;
  }

  static bool _matchesY(Rect rect, double y) {
    const epsilon = 0.5;
    return (rect.top - y).abs() <= epsilon ||
        (rect.center.dy - y).abs() <= epsilon ||
        (rect.bottom - y).abs() <= epsilon;
  }
}

class BoardAlignmentPainter extends CustomPainter {
  const BoardAlignmentPainter({
    required this.guides,
    required this.viewportOffset,
    required this.viewportScale,
  });

  final List<AlignmentGuide> guides;
  final Offset viewportOffset;
  final double viewportScale;

  @override
  void paint(Canvas canvas, Size size) {
    if (guides.isEmpty) {
      return;
    }
    canvas.save();
    canvas.translate(viewportOffset.dx, viewportOffset.dy);
    canvas.scale(viewportScale);
    final paint = Paint()
      ..color = AppPalette.accent.withValues(alpha: 0.42)
      ..strokeWidth = 1 / viewportScale
      ..strokeCap = StrokeCap.round;
    final dashLength = 4 / viewportScale;
    final gapLength = 4 / viewportScale;
    for (final guide in guides) {
      switch (guide.axis) {
        case AlignmentGuideAxis.vertical:
          _drawDashedLine(
            canvas,
            Offset(guide.value, guide.start),
            Offset(guide.value, guide.end),
            paint,
            dashLength,
            gapLength,
          );
        case AlignmentGuideAxis.horizontal:
          _drawDashedLine(
            canvas,
            Offset(guide.start, guide.value),
            Offset(guide.end, guide.value),
            paint,
            dashLength,
            gapLength,
          );
      }
    }
    canvas.restore();
  }

  void _drawDashedLine(
    Canvas canvas,
    Offset start,
    Offset end,
    Paint paint,
    double dashLength,
    double gapLength,
  ) {
    final delta = end - start;
    final length = delta.distance;
    if (length <= 0) {
      return;
    }
    final direction = delta / length;
    var distance = 0.0;
    while (distance < length) {
      final segmentEnd = math.min(distance + dashLength, length);
      canvas.drawLine(
        start + direction * distance,
        start + direction * segmentEnd,
        paint,
      );
      distance += dashLength + gapLength;
    }
  }

  @override
  bool shouldRepaint(covariant BoardAlignmentPainter oldDelegate) => true;
}
