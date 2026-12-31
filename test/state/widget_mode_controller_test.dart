import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flics_thing/data/widget_mode_config_store.dart';
import 'package:flics_thing/state/widget_mode_controller.dart';

import '../support/fake_system_window_port.dart';

void main() {
  late Directory temporary;
  late WidgetModeConfigStore store;
  late FakeSystemWindowPort port;
  late WidgetModeController controller;

  setUp(() {
    temporary = Directory.systemTemp.createTempSync('flics_widget_state_');
    store = WidgetModeConfigStore(
      '${temporary.path}${Platform.pathSeparator}widget-mode-config.json',
    );
    port = FakeSystemWindowPort();
    controller = WidgetModeController(store: store, port: port);
  });

  tearDown(() {
    controller.dispose();
    if (temporary.existsSync()) {
      temporary.deleteSync(recursive: true);
    }
  });

  test('初始为非激活状态', () {
    expect(controller.isActive, isFalse);
    expect(controller.config, const WidgetModeConfig());
  });

  test('进入组件模式：贴靠右边缘垂直居中，无边框、不占任务栏', () async {
    final activated = await controller.enter();
    expect(activated, isTrue);
    expect(controller.isActive, isTrue);
    expect(port.applied, hasLength(1));
    final geometry = port.applied.single;
    // 1920x1080 显示器，360x520 窗口：x = 1920 - 360 - 8 = 1552
    expect(geometry.x, 1552);
    expect(geometry.y, 280);
    expect(geometry.width, 360);
    expect(geometry.height, 520);
    expect(geometry.frameless, isTrue);
    expect(geometry.skipTaskbar, isTrue);
    expect(geometry.onTop, isFalse);
  });

  test('左侧贴靠', () async {
    controller.updateConfig(const WidgetModeConfig(side: WidgetModeSide.left));
    await controller.enter();
    expect(port.applied.single.x, 8);
  });

  test('置顶配置传递到窗口', () async {
    controller.updateConfig(const WidgetModeConfig(floatOnTop: true));
    await controller.enter();
    expect(port.applied.single.onTop, isTrue);
  });

  test('退出组件模式恢复进入前的窗口形态', () async {
    await controller.enter();
    await controller.exit();
    expect(controller.isActive, isFalse);
    final restored = port.currentGeometry;
    expect(restored.frameless, isFalse);
    expect(restored.skipTaskbar, isFalse);
    expect(restored.x, 100);
    expect(restored.width, 1280);
  });

  test('激活中更新配置会立即重新应用几何', () async {
    await controller.enter();
    await controller.updateConfig(const WidgetModeConfig(width: 420));
    expect(port.applied, hasLength(2));
    expect(port.applied.last.width, 420);
    expect(port.applied.last.x, 1492); // 1920 - 420 - 8
  });

  test('端口异常时不进入激活状态并记录错误', () async {
    port.error = Exception('模拟窗口不可用');
    final activated = await controller.enter();
    expect(activated, isFalse);
    expect(controller.isActive, isFalse);
    expect(controller.lastError, isNotNull);
  });

  test('配置持久化并可在重启后恢复', () async {
    await controller.updateConfig(
      const WidgetModeConfig(boardId: 'board-9', side: WidgetModeSide.left),
    );
    final reopened = WidgetModeController(store: store, port: port);
    expect(reopened.config.boardId, 'board-9');
    expect(reopened.config.side, WidgetModeSide.left);
    reopened.dispose();
  });
}
