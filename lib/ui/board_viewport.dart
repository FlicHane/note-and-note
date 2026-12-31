import 'dart:math' as math;

import 'package:flutter/cupertino.dart';

import 'app_palette.dart';

class BoardGrid {
  const BoardGrid._();

  static const double spacing = 28;

  static Offset snap(Offset position) {
    return Offset(
      (position.dx / spacing).round() * spacing,
      (position.dy / spacing).round() * spacing,
    );
  }
}

class BoardViewportController extends ChangeNotifier {
  BoardViewportController({
    double initialScale = 1,
    Offset initialOffset = Offset.zero,
  }) : _scale = initialScale.clamp(minScale, maxScale).toDouble(),
       _offset = initialOffset;

  Size _viewportSize = Size.zero;
  double _scale;
  Offset _offset;

  static const double minScale = 0.4;
  static const double maxScale = 2.5;

  Size get viewportSize => _viewportSize;
  double get scale => _scale;
  Offset get offset => _offset;

  Offset toScreen(Offset world) => world * _scale + _offset;

  Offset toWorld(Offset screen) => (screen - _offset) / _scale;

  void setViewportSize(Size size) {
    if (size == _viewportSize || size.isEmpty) {
      return;
    }
    if (!_viewportSize.isEmpty) {
      final centerInWorld = toWorld(_viewportSize.center(Offset.zero));
      _offset = size.center(Offset.zero) - centerInWorld * _scale;
    }
    _viewportSize = size;
    notifyListeners();
  }

  void panBy(Offset delta) {
    if (delta == Offset.zero) {
      return;
    }
    _offset += delta;
    notifyListeners();
  }

  void jumpTo({required double scale, required Offset offset}) {
    final nextScale = scale.clamp(minScale, maxScale).toDouble();
    if (nextScale == _scale && offset == _offset) {
      return;
    }
    _scale = nextScale;
    _offset = offset;
    notifyListeners();
  }

  void zoomAt(Offset focalPoint, double factor) {
    if (!factor.isFinite || factor <= 0) {
      return;
    }
    final nextScale = (_scale * factor).clamp(minScale, maxScale).toDouble();
    if (nextScale == _scale) {
      return;
    }
    final worldAtFocal = toWorld(focalPoint);
    _scale = nextScale;
    _offset = focalPoint - worldAtFocal * _scale;
    notifyListeners();
  }

  void setScale(double value, {Offset? focalPoint}) {
    final target = value.clamp(minScale, maxScale).toDouble();
    zoomAt(focalPoint ?? _viewportSize.center(Offset.zero), target / _scale);
  }

  void centerOn(Offset worldTopLeft, {Size cardSize = const Size(240, 96)}) {
    if (_viewportSize.isEmpty) {
      return;
    }
    final worldCenter =
        worldTopLeft + Offset(cardSize.width / 2, cardSize.height / 2);
    _offset = _viewportSize.center(Offset.zero) - worldCenter * _scale;
    notifyListeners();
  }
}

class BoardDotGridPainter extends CustomPainter {
  const BoardDotGridPainter({required this.offset, required this.scale});

  final Offset offset;
  final double scale;

  @override
  void paint(Canvas canvas, Size size) {
    final step = BoardGrid.spacing * scale;
    if (step < 7) {
      return;
    }
    final paint = Paint()..color = AppPalette.dot;
    var x = offset.dx % step;
    var y = offset.dy % step;
    if (x > 0) x -= step;
    if (y > 0) y -= step;
    for (; x <= size.width; x += step) {
      for (var pointY = y; pointY <= size.height; pointY += step) {
        canvas.drawCircle(
          Offset(x, pointY),
          math.max(0.8, 1.15 * scale),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant BoardDotGridPainter oldDelegate) =>
      oldDelegate.offset != offset || oldDelegate.scale != scale;
}
