import 'dart:math' as math;

import 'package:flutter/cupertino.dart';

import '../domain/card.dart';
import '../domain/tree_layout.dart';
import 'app_palette.dart';

typedef ArrowRef = ({String sourceId, String targetId});

class BoardRelationGeometry {
  const BoardRelationGeometry._();

  static ({Offset start, Offset end}) arrowEndpoints(Rect source, Rect target) {
    final dx = target.center.dx - source.center.dx;
    final dy = target.center.dy - source.center.dy;
    final ArrowSide sourceSide;
    final ArrowSide targetSide;
    if (dx.abs() >= dy.abs()) {
      if (dx >= 0) {
        sourceSide = ArrowSide.right;
        targetSide = ArrowSide.left;
      } else {
        sourceSide = ArrowSide.left;
        targetSide = ArrowSide.right;
      }
    } else {
      if (dy >= 0) {
        sourceSide = ArrowSide.bottom;
        targetSide = ArrowSide.top;
      } else {
        sourceSide = ArrowSide.top;
        targetSide = ArrowSide.bottom;
      }
    }
    return (
      start: arrowAnchorOnSide(source, sourceSide),
      end: arrowAnchorOnSide(target, targetSide),
    );
  }

  static ArrowRef? arrowAt({
    required TreeLayout layout,
    required List<Card> cards,
    required Offset worldPoint,
    double tolerance = 7,
  }) {
    ArrowRef? closest;
    var closestDistance = double.infinity;
    for (final source in cards) {
      final sourceRect = layout.rectOf(source.id);
      if (sourceRect == null) {
        continue;
      }
      for (final arrow in source.arrows) {
        final targetRect = layout.rectOf(arrow.targetId);
        if (targetRect == null) {
          continue;
        }
        final points = arrowEndpoints(sourceRect, targetRect);
        final distance = _distanceToSegment(
          worldPoint,
          points.start,
          points.end,
        );
        if (distance <= tolerance && distance < closestDistance) {
          closestDistance = distance;
          closest = (sourceId: source.id, targetId: arrow.targetId);
        }
      }
    }
    return closest;
  }

  static double _distanceToSegment(Offset point, Offset a, Offset b) {
    final dx = b.dx - a.dx;
    final dy = b.dy - a.dy;
    final lengthSquared = dx * dx + dy * dy;
    if (lengthSquared == 0) {
      return (point - a).distance;
    }
    final t =
        (((point.dx - a.dx) * dx + (point.dy - a.dy) * dy) / lengthSquared)
            .clamp(0.0, 1.0)
            .toDouble();
    final projection = Offset(a.dx + dx * t, a.dy + dy * t);
    return (point - projection).distance;
  }
}

class BoardRelationsPainter extends CustomPainter {
  const BoardRelationsPainter({
    required this.layout,
    required this.cards,
    required this.viewportOffset,
    required this.viewportScale,
    this.selectedArrow,
    this.hoveredArrow,
    this.previewSourceId,
    this.previewSourceSide,
    this.previewEnd,
    this.reorderStart,
    this.reorderEnd,
  });

  final TreeLayout layout;
  final List<Card> cards;
  final Offset viewportOffset;
  final double viewportScale;
  final ArrowRef? selectedArrow;
  final ArrowRef? hoveredArrow;
  final String? previewSourceId;
  final ArrowSide? previewSourceSide;
  final Offset? previewEnd;
  final Offset? reorderStart;
  final Offset? reorderEnd;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(viewportOffset.dx, viewportOffset.dy);
    canvas.scale(viewportScale);
    _paintMountLines(canvas);
    _paintArrows(canvas);
    _paintArrowPreview(canvas);
    _paintReorderLine(canvas);
    canvas.restore();
  }

  void _paintMountLines(Canvas canvas) {
    final paint = Paint()
      ..color = AppPalette.treeLine
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    for (final entry in layout.childrenByParent.entries) {
      final parentRect = layout.rectOf(entry.key);
      if (parentRect == null || entry.value.isEmpty) {
        continue;
      }
      final childRects = entry.value
          .map(layout.rectOf)
          .whereType<Rect>()
          .toList(growable: false);
      if (childRects.isEmpty) {
        continue;
      }
      const minBranchLength = 36.0;
      final firstChildLeft = childRects
          .map((rect) => rect.left)
          .reduce(math.min);
      final trunkX = math.min(
        parentRect.center.dx,
        firstChildLeft - minBranchLength,
      );
      final lastCenterY = childRects.last.center.dy;
      canvas.drawLine(
        Offset(trunkX, parentRect.bottom),
        Offset(trunkX, lastCenterY),
        paint,
      );
      for (final childRect in childRects) {
        canvas.drawLine(
          Offset(trunkX, childRect.center.dy),
          Offset(childRect.left, childRect.center.dy),
          paint,
        );
      }
    }
  }

  void _paintArrows(Canvas canvas) {
    final cardsById = {for (final card in cards) card.id: card};
    for (final source in cards) {
      final sourceRect = layout.rectOf(source.id);
      if (sourceRect == null) {
        continue;
      }
      for (final arrow in source.arrows) {
        final target = cardsById[arrow.targetId];
        final targetRect = layout.rectOf(arrow.targetId);
        if (target == null || targetRect == null) {
          continue;
        }
        final active =
            selectedArrow == (sourceId: source.id, targetId: arrow.targetId) ||
            hoveredArrow == (sourceId: source.id, targetId: arrow.targetId);
        final points = BoardRelationGeometry.arrowEndpoints(
          sourceRect,
          targetRect,
        );
        _paintArrow(
          canvas,
          points.start,
          points.end,
          active ? AppPalette.arrowActive : AppPalette.arrow,
          active ? 2.2 : 1.45,
        );
      }
    }
  }

  void _paintArrowPreview(Canvas canvas) {
    final sourceRect = previewSourceId == null
        ? null
        : layout.rectOf(previewSourceId!);
    final side = previewSourceSide;
    final end = previewEnd;
    if (sourceRect == null || side == null || end == null) {
      return;
    }
    _paintArrow(
      canvas,
      arrowAnchorOnSide(sourceRect, side),
      end,
      AppPalette.accent,
      2,
    );
  }

  void _paintArrow(
    Canvas canvas,
    Offset start,
    Offset end,
    Color color,
    double width,
  ) {
    final vector = end - start;
    final length = vector.distance;
    if (length < 2) {
      return;
    }
    final unit = vector / length;
    const headLength = 10.0;
    const headWidth = 4.6;
    final base = end - unit * headLength;
    final normal = Offset(-unit.dy, unit.dx);

    final paint = Paint()
      ..color = color
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    canvas.drawLine(start, base, paint);

    final head = Path()
      ..moveTo(end.dx, end.dy)
      ..lineTo(base.dx + normal.dx * headWidth, base.dy + normal.dy * headWidth)
      ..lineTo(base.dx - normal.dx * headWidth, base.dy - normal.dy * headWidth)
      ..close();
    canvas.drawPath(
      head,
      Paint()
        ..color = color
        ..style = PaintingStyle.fill,
    );
  }

  void _paintReorderLine(Canvas canvas) {
    final start = reorderStart;
    final end = reorderEnd;
    if (start == null || end == null) {
      return;
    }
    canvas.drawLine(
      start,
      end,
      Paint()
        ..color = AppPalette.accent
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant BoardRelationsPainter oldDelegate) {
    return true;
  }
}
