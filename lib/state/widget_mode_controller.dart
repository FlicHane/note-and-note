import 'dart:ui' show Size;

import 'package:flutter/foundation.dart';

import '../data/widget_mode_config_store.dart';
import 'system_window_port.dart';

/// 桌面组件模式状态机：管理配置、进出模式与窗口形态切换。
class WidgetModeController extends ChangeNotifier {
  WidgetModeController({required this.store, required this.port})
    : config = store.load();

  final WidgetModeConfigStore store;
  final SystemWindowPort port;

  WidgetModeConfig config;
  bool _isActive = false;
  String? _lastError;
  WindowGeometry? _previousGeometry;

  static const double _edgeMargin = 8;

  bool get isActive => _isActive;
  String? get lastError => _lastError;

  WindowGeometry computeGeometry(WidgetModeConfig config, Size displaySize) {
    final x = config.side == WidgetModeSide.right
        ? displaySize.width - config.width - _edgeMargin
        : _edgeMargin;
    final y = ((displaySize.height - config.height) / 2).clamp(
      0.0,
      displaySize.height,
    );
    return WindowGeometry(
      x: x,
      y: y,
      width: config.width,
      height: config.height,
      frameless: true,
      skipTaskbar: true,
      onTop: config.floatOnTop,
    );
  }

  /// 进入组件模式。返回是否成功。
  Future<bool> enter() async {
    try {
      _previousGeometry = await port.geometry();
      final displaySize = await port.primaryDisplaySize();
      await port.applyGeometry(computeGeometry(config, displaySize));
      _isActive = true;
      _lastError = null;
    } on Object catch (error) {
      _previousGeometry = null;
      _lastError = '进入桌面组件模式失败：$error';
    }
    notifyListeners();
    return _isActive;
  }

  /// 退出组件模式并恢复进入前的窗口形态。
  Future<void> exit() async {
    final previous = _previousGeometry;
    if (previous == null) {
      return;
    }
    try {
      await port.applyGeometry(previous);
      _lastError = null;
    } on Object catch (error) {
      _lastError = '退出桌面组件模式失败：$error';
    }
    _isActive = false;
    _previousGeometry = null;
    notifyListeners();
  }

  /// 更新配置：持久化；若正在组件模式中则立即重新应用窗口几何。
  Future<void> updateConfig(WidgetModeConfig newConfig) async {
    config = newConfig;
    store.save(config);
    if (_isActive) {
      try {
        final displaySize = await port.primaryDisplaySize();
        await port.applyGeometry(computeGeometry(config, displaySize));
        _lastError = null;
      } on Object catch (error) {
        _lastError = '应用组件模式配置失败：$error';
      }
    }
    notifyListeners();
  }
}
