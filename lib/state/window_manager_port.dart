import 'dart:ui' show Offset, Size;

import 'package:screen_retriever/screen_retriever.dart';
import 'package:window_manager/window_manager.dart';

import 'system_window_port.dart';

/// 基于 `window_manager`（nativeapi `Window`）的 [SystemWindowPort] 真实现。
class WindowManagerSystemWindowPort implements SystemWindowPort {
  const WindowManagerSystemWindowPort();

  Window get _window => WindowManager.instance.getCurrent()!;

  @override
  Future<Size> primaryDisplaySize() async {
    final display = DisplayManager.instance.getPrimary();
    final size = display?.size.toSize();
    final workArea = display?.workArea;
    return Size(
      workArea?.width ?? size?.width ?? 0,
      workArea?.height ?? size?.height ?? 0,
    );
  }

  @override
  Future<WindowGeometry> geometry() async {
    final window = _window;
    final position = window.position.toOffset();
    final size = window.size.toSize();
    return WindowGeometry(
      x: position.dx,
      y: position.dy,
      width: size.width,
      height: size.height,
      frameless: window.titleBarStyle == TitleBarStyle.hidden,
      skipTaskbar: !window.isVisibleInTaskbar,
      onTop: window.isAlwaysOnTop,
    );
  }

  @override
  Future<void> applyGeometry(WindowGeometry geometry) async {
    final window = _window;
    window.titleBarStyle = geometry.frameless
        ? TitleBarStyle.hidden
        : TitleBarStyle.normal;
    window.setSize(Size(geometry.width, geometry.height).toNative(), false);
    window.position = Offset(geometry.x, geometry.y).toNative();
    window.isVisibleInTaskbar = !geometry.skipTaskbar;
    window.isAlwaysOnTop = geometry.onTop;
    window.isAlwaysOnBottom = !geometry.onTop;
  }
}
