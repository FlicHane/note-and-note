import 'dart:ui' show Size;

/// 一次窗口形态的完整描述。
class WindowGeometry {
  const WindowGeometry({
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    required this.frameless,
    required this.skipTaskbar,
    required this.onTop,
  });

  final double x;
  final double y;
  final double width;
  final double height;
  final bool frameless;
  final bool skipTaskbar;
  final bool onTop;

  @override
  String toString() =>
      'WindowGeometry(x: $x, y: $y, width: $width, height: $height, '
      'frameless: $frameless, skipTaskbar: $skipTaskbar, onTop: $onTop)';
}

/// 对宿主窗口与显示器的控制端口。
/// 真实实现见 `window_manager_port.dart`；测试用 `FakeSystemWindowPort`。
abstract interface class SystemWindowPort {
  /// 主显示器逻辑尺寸（DIP）。
  Future<Size> primaryDisplaySize();

  /// 当前窗口几何与形态。
  Future<WindowGeometry> geometry();

  /// 应用一次完整的窗口几何与形态。
  Future<void> applyGeometry(WindowGeometry geometry);
}
