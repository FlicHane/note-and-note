import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flics_thing/ui/board_viewport.dart';

void main() {
  test('屏幕坐标与板子坐标可以互相转换', () {
    final viewport = BoardViewportController()
      ..setViewportSize(const Size(800, 600))
      ..panBy(const Offset(120, -30))
      ..zoomAt(const Offset(300, 200), 1.5);

    final world = viewport.toWorld(const Offset(420, 260));
    expect(viewport.toScreen(world).dx, closeTo(420, 0.0001));
    expect(viewport.toScreen(world).dy, closeTo(260, 0.0001));
    viewport.dispose();
  });

  test('缩放保持焦点下的板子坐标不变，并限制范围', () {
    final viewport = BoardViewportController()
      ..setViewportSize(const Size(800, 600));
    const focus = Offset(250, 180);
    final before = viewport.toWorld(focus);

    viewport.zoomAt(focus, 1.8);
    final after = viewport.toWorld(focus);
    expect(after.dx, closeTo(before.dx, 0.0001));
    expect(after.dy, closeTo(before.dy, 0.0001));

    viewport.zoomAt(focus, 1000);
    expect(viewport.scale, BoardViewportController.maxScale);
    viewport.zoomAt(focus, 0.0001);
    expect(viewport.scale, BoardViewportController.minScale);
    viewport.dispose();
  });

  test('平移改变屏幕位置，居中让目标卡片位于视口中心', () {
    final viewport = BoardViewportController()
      ..setViewportSize(const Size(800, 600));
    expect(viewport.toScreen(const Offset(10, 20)), const Offset(10, 20));

    viewport.panBy(const Offset(50, -20));
    expect(viewport.toScreen(const Offset(10, 20)), const Offset(60, 0));

    viewport.setScale(1.5);
    viewport.centerOn(const Offset(1000, 800), cardSize: const Size(240, 96));
    final center = viewport.toScreen(const Offset(1120, 848));
    expect(center.dx, closeTo(400, 0.0001));
    expect(center.dy, closeTo(300, 0.0001));
    viewport.dispose();
  });

  test('调整视口尺寸时保持中心处的板子坐标不变', () {
    final viewport = BoardViewportController()
      ..setViewportSize(const Size(800, 600))
      ..panBy(const Offset(120, -30))
      ..zoomAt(const Offset(300, 200), 1.5);
    final centerInWorld = viewport.toWorld(const Offset(400, 300));
    final initialOffset = viewport.offset;

    viewport.setViewportSize(const Size(1200, 800));

    final resizedCenterInWorld = viewport.toWorld(const Offset(600, 400));
    expect(resizedCenterInWorld.dx, closeTo(centerInWorld.dx, 0.0001));
    expect(resizedCenterInWorld.dy, closeTo(centerInWorld.dy, 0.0001));
    expect(viewport.offset.dx, closeTo(initialOffset.dx + 200, 0.0001));
    expect(viewport.offset.dy, closeTo(initialOffset.dy + 100, 0.0001));

    viewport.setViewportSize(const Size(800, 600));

    expect(viewport.offset.dx, closeTo(initialOffset.dx, 0.0001));
    expect(viewport.offset.dy, closeTo(initialOffset.dy, 0.0001));
    viewport.dispose();
  });
}
