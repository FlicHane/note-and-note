import 'dart:ui' show Size;

import 'package:flics_thing/state/system_window_port.dart';

class FakeSystemWindowPort implements SystemWindowPort {
  FakeSystemWindowPort({
    this.displaySize = const Size(1920, 1080),
    WindowGeometry? currentGeometry,
    this.error,
  }) : currentGeometry =
           currentGeometry ??
           const WindowGeometry(
             x: 100,
             y: 100,
             width: 1280,
             height: 720,
             frameless: false,
             skipTaskbar: false,
             onTop: false,
           );

  Size displaySize;
  WindowGeometry currentGeometry;
  Object? error;
  final List<WindowGeometry> applied = [];

  @override
  Future<Size> primaryDisplaySize() async {
    if (error != null) {
      throw error!;
    }
    return displaySize;
  }

  @override
  Future<WindowGeometry> geometry() async {
    if (error != null) {
      throw error!;
    }
    return currentGeometry;
  }

  @override
  Future<void> applyGeometry(WindowGeometry geometry) async {
    if (error != null) {
      throw error!;
    }
    applied.add(geometry);
    currentGeometry = geometry;
  }
}
