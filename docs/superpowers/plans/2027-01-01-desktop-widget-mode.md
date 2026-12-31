# 桌面组件模式（PR1）实施计划

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 为 Note and Note 增加"桌面组件模式"：无边框小窗口贴靠屏幕左/右边缘，可配置白板/尺寸/层级（置顶/置底），可随时退出并恢复原窗口状态。

**Architecture:** 窗口行为通过 `SystemWindowPort` 接口抽象，真实实现走 window_manager，测试用 Fake；配置持久化仿照 `ViewportStateStore`；UI 复用项目自带的 Fluent 组件库。所有新增代码遵循仓库现有 data/state/ui 分层。

**Tech Stack:** Flutter 3.50.4 (CupertinoApp + 自制 Fluent 组件)、window_manager ^0.7.2、screen_retriever、flutter_test。

**设计文档:** `docs/superpowers/specs/2027-01-01-liquid-glass-widget-design.md`

**环境准备（每个子智能体都必须遵守）:**

- 仓库根目录：`D:/Note-and-Note-Windows/source/note-and-note`
- flutter 不在默认 PATH，bash 中先执行：`export PATH="/d/flutter/bin:$PATH"`
- 镜像环境变量（bash）：`export PUB_HOSTED_URL=https://pub.flutter-io.cn FLUTTER_STORAGE_BASE_URL=https://storage.flutter-io.cn`
- 提交信息用中文 Conventional Commits（`feat:` / `test:` / `chore:`），不要加 Co-authored-by 尾注之外的任何路径信息（.githooks 会拦截绝对路径）
- git hooks 已通过 `core.hooksPath .githooks` 启用，正常提交即可

---

## File Structure

```
lib/data/widget_mode_config_store.dart      # 新建：配置模型 + JSON 持久化
lib/state/system_window_port.dart           # 新建：窗口控制接口 + WindowGeometry
lib/state/window_manager_port.dart          # 新建：window_manager 真实现
lib/state/widget_mode_controller.dart       # 新建：模式状态机
lib/ui/widget_mode_settings_page.dart       # 新建：组件模式设置页
lib/ui/widget_mode_toolbar.dart             # 新建：组件模式退出工具条
lib/ui/board_menu.dart                      # 修改：新增两个菜单项
lib/ui/board_page.dart                      # 修改：接线 + 工具条挂载
lib/app.dart                                # 修改：透传 controller
lib/main.dart                               # 修改：构造 store/controller/port
pubspec.yaml                                # 修改：新增依赖
test/data/widget_mode_config_store_test.dart    # 新建
test/state/widget_mode_controller_test.dart     # 新建
test/support/fake_system_window_port.dart       # 新建
test/ui/widget_mode_toolbar_test.dart           # 新建
```

---

### Task 1: 创建分支并添加依赖

**Files:**
- Modify: `pubspec.yaml`（由 `flutter pub add` 自动改）

- [ ] **Step 1: 创建功能分支**

```bash
cd "D:/Note-and-Note-Windows/source/note-and-note"
export PATH="/d/flutter/bin:$PATH" PUB_HOSTED_URL=https://pub.flutter-io.cn FLUTTER_STORAGE_BASE_URL=https://storage.flutter-io.cn
git checkout -b feat/desktop-widget-mode
```

Expected: `Switched to a new branch 'feat/desktop-widget-mode'`

- [ ] **Step 2: 添加依赖**

```bash
flutter pub add window_manager screen_retriever
```

Expected: `pubspec.yaml` 出现 `window_manager: ^0.7.x` 与 `screen_retriever: ^0.x.x`，`Got dependencies!`

- [ ] **Step 3: 验证分析通过**

```bash
flutter analyze
```

Expected: `No issues found!`

- [ ] **Step 4: 提交**

```bash
git add pubspec.yaml pubspec.lock
git commit -m "chore: 添加桌面组件模式所需的窗口管理依赖"
```

---

### Task 2: WidgetModeConfig 与 WidgetModeConfigStore（数据层，TDD）

**Files:**
- Create: `lib/data/widget_mode_config_store.dart`
- Test: `test/data/widget_mode_config_store_test.dart`

- [ ] **Step 1: 写失败测试**

`test/data/widget_mode_config_store_test.dart` 完整内容：

```dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flics_thing/data/widget_mode_config_store.dart';

void main() {
  late Directory temporary;
  late WidgetModeConfigStore store;

  setUp(() {
    temporary = Directory.systemTemp.createTempSync('flics_widget_config_');
    store = WidgetModeConfigStore(
      '${temporary.path}${Platform.pathSeparator}widget-mode-config.json',
    );
  });

  tearDown(() {
    if (temporary.existsSync()) {
      temporary.deleteSync(recursive: true);
    }
  });

  test('缺少配置文件时返回默认配置', () {
    expect(store.load(), const WidgetModeConfig());
  });

  test('保存后重新加载返回相同配置', () {
    store.save(
      const WidgetModeConfig(
        boardId: 'board-1',
        width: 420,
        height: 600,
        side: WidgetModeSide.left,
        floatOnTop: true,
      ),
    );
    expect(
      store.load(),
      const WidgetModeConfig(
        boardId: 'board-1',
        width: 420,
        height: 600,
        side: WidgetModeSide.left,
        floatOnTop: true,
      ),
    );
  });

  test('文件损坏时回退默认配置', () {
    final file = File(store.filePath);
    file.parent.createSync(recursive: true);
    file.writeAsStringSync('not-json{{{');
    expect(store.load(), const WidgetModeConfig());
  });

  test('字段非法时回退默认配置', () {
    final file = File(store.filePath);
    file.parent.createSync(recursive: true);
    file.writeAsStringSync('{"width": "abc", "side": "up"}');
    expect(store.load(), const WidgetModeConfig());
  });

  test('尺寸越界时回退默认配置', () {
    final file = File(store.filePath);
    file.parent.createSync(recursive: true);
    file.writeAsStringSync('{"width": 100, "height": 2000}');
    expect(store.load(), const WidgetModeConfig());
  });

  test('覆盖保存只保留最新配置', () {
    store.save(const WidgetModeConfig(width: 320, height: 480));
    store.save(const WidgetModeConfig(width: 420, height: 600));
    final loaded = store.load();
    expect(loaded.width, 420);
    expect(loaded.height, 600);
  });
}
```

- [ ] **Step 2: 运行测试确认失败**

```bash
flutter test test/data/widget_mode_config_store_test.dart
```

Expected: FAIL（`widget_mode_config_store.dart` 不存在，编译错误）

- [ ] **Step 3: 实现**

`lib/data/widget_mode_config_store.dart` 完整内容：

```dart
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

enum WidgetModeSide { left, right }

class WidgetModeConfig {
  const WidgetModeConfig({
    this.boardId = 'default',
    this.width = 360,
    this.height = 520,
    this.side = WidgetModeSide.right,
    this.floatOnTop = false,
  });

  final String boardId;
  final double width;
  final double height;
  final WidgetModeSide side;
  final bool floatOnTop;

  WidgetModeConfig copyWith({
    String? boardId,
    double? width,
    double? height,
    WidgetModeSide? side,
    bool? floatOnTop,
  }) {
    return WidgetModeConfig(
      boardId: boardId ?? this.boardId,
      width: width ?? this.width,
      height: height ?? this.height,
      side: side ?? this.side,
      floatOnTop: floatOnTop ?? this.floatOnTop,
    );
  }

  Map<String, Object> toJson() => <String, Object>{
    'boardId': boardId,
    'width': width,
    'height': height,
    'side': side == WidgetModeSide.left ? 'left' : 'right',
    'floatOnTop': floatOnTop,
  };

  static WidgetModeConfig fromJson(Map<String, Object?> json) {
    final boardId = json['boardId'];
    if (boardId is! String || boardId.isEmpty) {
      throw const FormatException('boardId 无效');
    }
    final width = json['width'];
    if (width is! num || !width.isFinite || width < 240 || width > 800) {
      throw const FormatException('width 无效');
    }
    final height = json['height'];
    if (height is! num || !height.isFinite || height < 320 || height > 1000) {
      throw const FormatException('height 无效');
    }
    final side = json['side'];
    if (side == 'left') {
      // ok
    } else if (side != 'right') {
      throw const FormatException('side 无效');
    }
    final floatOnTop = json['floatOnTop'];
    if (floatOnTop is! bool) {
      throw const FormatException('floatOnTop 无效');
    }
    return WidgetModeConfig(
      boardId: boardId,
      width: width.toDouble(),
      height: height.toDouble(),
      side: side == 'left' ? WidgetModeSide.left : WidgetModeSide.right,
      floatOnTop: floatOnTop,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is WidgetModeConfig &&
      other.boardId == boardId &&
      other.width == width &&
      other.height == height &&
      other.side == side &&
      other.floatOnTop == floatOnTop;

  @override
  int get hashCode => Object.hash(boardId, width, height, side, floatOnTop);
}

class WidgetModeConfigStore {
  WidgetModeConfigStore(this.filePath);

  final String filePath;

  WidgetModeConfig load() {
    final file = File(filePath);
    if (!file.existsSync()) {
      return const WidgetModeConfig();
    }
    try {
      final decoded = jsonDecode(file.readAsStringSync());
      if (decoded is Map<String, Object?>) {
        return WidgetModeConfig.fromJson(
          Map<String, Object?>.from(decoded),
        );
      }
    } on Object {
      return const WidgetModeConfig();
    }
    return const WidgetModeConfig();
  }

  void save(WidgetModeConfig config) {
    final file = File(filePath);
    file.parent.createSync(recursive: true);
    final temporary = File(
      '${file.path}.${DateTime.now().microsecondsSinceEpoch}.tmp',
    );
    try {
      temporary.writeAsStringSync(
        const JsonEncoder.withIndent('  ').convert(config.toJson()),
        flush: true,
      );
      if (file.existsSync()) {
        file.deleteSync();
      }
      temporary.renameSync(file.path);
    } finally {
      if (temporary.existsSync()) {
        temporary.deleteSync();
      }
    }
  }

  static String pathForSupportDirectory(String supportDirectory) =>
      p.join(supportDirectory, 'widget-mode-config.json');
}
```

- [ ] **Step 4: 运行测试确认通过**

```bash
flutter test test/data/widget_mode_config_store_test.dart
```

Expected: 全部 PASS（6 个测试）

- [ ] **Step 5: 提交**

```bash
git add lib/data/widget_mode_config_store.dart test/data/widget_mode_config_store_test.dart
git commit -m "feat: 桌面组件模式配置模型与持久化存储"
```

---

### Task 3: SystemWindowPort 接口与 Fake 实现

**Files:**
- Create: `lib/state/system_window_port.dart`
- Create: `test/support/fake_system_window_port.dart`

- [ ] **Step 1: 实现接口**

`lib/state/system_window_port.dart` 完整内容：

```dart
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
```

- [ ] **Step 2: 实现 Fake**

`test/support/fake_system_window_port.dart` 完整内容：

```dart
import 'dart:ui' show Size;

import 'package:flics_thing/state/system_window_port.dart';

class FakeSystemWindowPort implements SystemWindowPort {
  FakeSystemWindowPort({
    this.displaySize = const Size(1920, 1080),
    WindowGeometry? currentGeometry,
    Object? error,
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
           ),
       error = error;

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
```

- [ ] **Step 3: 验证**

```bash
flutter analyze
```

Expected: `No issues found!`

- [ ] **Step 4: 提交**

```bash
git add lib/state/system_window_port.dart test/support/fake_system_window_port.dart
git commit -m "feat: 抽象窗口控制端口与测试假件"
```

---

### Task 4: WindowManagerSystemWindowPort 真实现

**Files:**
- Create: `lib/state/window_manager_port.dart`

**注意：** window_manager 0.7.x 的 native API 成员名以实际安装版本为准。若下述属性/方法名与编译结果不符（例如 `position` 赋值、`isVisibleInTaskbar`、`isAlwaysOnTop`/`isAlwaysOnBottom` 的读写形式），**只允许在本文件内调整**，`SystemWindowPort` 接口与调用方不得改动。

- [ ] **Step 1: 实现**

`lib/state/window_manager_port.dart` 完整内容：

```dart
import 'dart:ui' show Offset, Size;

import 'package:screen_retriever/screen_retriever.dart';
import 'package:window_manager/window_manager.dart';

import 'system_window_port.dart';

class WindowManagerSystemWindowPort implements SystemWindowPort {
  const WindowManagerSystemWindowPort();

  Window get _window => WindowManager.instance.getCurrent()!;

  @override
  Future<Size> primaryDisplaySize() async {
    final display = await screenRetriever.getPrimaryDisplay();
    return Size(
      display.visibleSize?.width ?? display.size.width,
      display.visibleSize?.height ?? display.size.height,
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
```

- [ ] **Step 2: 编译验证并按需适配**

```bash
flutter analyze
```

Expected: `No issues found!`。若报 window_manager 相关成员不存在，按该包实际 API 修改本文件（保持接口不变），直到 analyze 通过。

- [ ] **Step 3: 提交**

```bash
git add lib/state/window_manager_port.dart
git commit -m "feat: 基于 window_manager 的窗口端口实现"
```

---

### Task 5: WidgetModeController（状态层，TDD）

**Files:**
- Create: `lib/state/widget_mode_controller.dart`
- Test: `test/state/widget_mode_controller_test.dart`

- [ ] **Step 1: 写失败测试**

`test/state/widget_mode_controller_test.dart` 完整内容：

```dart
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
    expect(port.currentGeometry, port.currentGeometry);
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
```

- [ ] **Step 2: 运行测试确认失败**

```bash
flutter test test/state/widget_mode_controller_test.dart
```

Expected: FAIL（`widget_mode_controller.dart` 不存在，编译错误）

- [ ] **Step 3: 实现**

`lib/state/widget_mode_controller.dart` 完整内容：

```dart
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
```

- [ ] **Step 4: 运行测试确认通过**

```bash
flutter test test/state/widget_mode_controller_test.dart
```

Expected: 全部 PASS（8 个测试）

- [ ] **Step 5: 提交**

```bash
git add lib/state/widget_mode_controller.dart test/state/widget_mode_controller_test.dart
git commit -m "feat: 桌面组件模式状态机与配置联动"
```

---

### Task 6: 接线 main / app / board_page 与菜单项

**Files:**
- Modify: `lib/main.dart`
- Modify: `lib/app.dart`
- Modify: `lib/ui/board_page.dart`
- Modify: `lib/ui/board_menu.dart`

**背景知识：** `main.dart` 在 `runApp` 前构造各 controller；`FlicsThingApp` 与 `BoardPage` 通过可选字段透传（仿照 `fontSettingsController` 的可空注入模式）。`BoardPage` 主 Stack 在 `board_page.dart:1369`。`showBoardMenu` 在 `board_page.dart:1555` 被调用。

- [ ] **Step 1: main.dart 构造控制器**

在 `lib/main.dart` 的 import 区新增：

```dart
import 'data/widget_mode_config_store.dart';
import 'state/widget_mode_controller.dart';
import 'state/window_manager_port.dart';
```

在 `main()` 中，`runApp(` 之前、`syncController` 构造之后新增：

```dart
  WidgetModeController? widgetModeController;
  if (Platform.isWindows) {
    try {
      widgetModeController = WidgetModeController(
        store: WidgetModeConfigStore(
          WidgetModeConfigStore.pathForSupportDirectory(
            supportDirectory.path,
          ),
        ),
        port: const WindowManagerSystemWindowPort(),
      );
    } on Object catch (error) {
      debugPrint('桌面组件模式不可用: $error');
    }
  }
```

并把参数加入 `runApp(FlicsThingApp(...))`：

```dart
      widgetModeController: widgetModeController,
```

- [ ] **Step 2: app.dart 透传**

`lib/app.dart`：import 区新增

```dart
import 'state/widget_mode_controller.dart';
```

`FlicsThingApp` 构造函数新增可空字段（放在 `viewportStateStore` 之后）：

```dart
    this.widgetModeController,
```

字段声明区新增：

```dart
  final WidgetModeController? widgetModeController;
```

`home: BoardPage(...)` 调用中新增参数：

```dart
        widgetModeController: widget.widgetModeController,
```

- [ ] **Step 3: board_menu.dart 新增菜单项**

`lib/ui/board_menu.dart`：`showBoardMenu` 签名在 `onRenameBoard` 之后新增两个可选参数：

```dart
  VoidCallback? onEnterWidgetMode,
  VoidCallback? onOpenWidgetModeSettings,
```

并同步加入 `_BoardMenu` 构造参数与字段：

```dart
  final VoidCallback? onEnterWidgetMode;
  final VoidCallback? onOpenWidgetModeSettings;
```

（`pageBuilder` 中构造 `_BoardMenu` 时同样传入这两个参数。）

在 `_BoardMenu` 的 `build` 里，`const FluentMenuDivider(),`（"新建板子"前的那个）之前插入：

```dart
                if (onEnterWidgetMode != null)
                  FluentMenuItem(
                    key: const ValueKey('board-widget-mode-item'),
                    onPressed: () {
                      onEnterWidgetMode!();
                      onClose();
                    },
                    child: const Row(
                      children: [
                        Icon(CupertinoIcons.sidebar_left, size: 16),
                        SizedBox(width: 8),
                        Expanded(child: Text('桌面组件模式')),
                      ],
                    ),
                  ),
                if (onOpenWidgetModeSettings != null)
                  FluentMenuItem(
                    key: const ValueKey('board-widget-settings-item'),
                    onPressed: () {
                      onOpenWidgetModeSettings!();
                      onClose();
                    },
                    child: const Row(
                      children: [
                        Icon(CupertinoIcons.gear, size: 16),
                        SizedBox(width: 8),
                        Expanded(child: Text('组件模式设置')),
                      ],
                    ),
                  ),
```

- [ ] **Step 4: board_page.dart 接线**

`lib/ui/board_page.dart`：

import 区新增：

```dart
import '../state/widget_mode_controller.dart';
import 'widget_mode_settings_page.dart';
import 'widget_mode_toolbar.dart';
```

`BoardPage` 构造函数新增（`initialViewport` 之前）：

```dart
    this.widgetModeController,
```

字段声明新增：

```dart
  final WidgetModeController? widgetModeController;
```

`_BoardPageState` 中（`_openBoardMenu` 附近）新增两个方法：

```dart
  Future<void> _enterWidgetMode() async {
    final controller = widget.widgetModeController;
    if (controller == null || controller.isActive) {
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    final config = controller.config;
    final hasBoard = widget.boardController.boards.any(
      (board) => board.id == config.boardId,
    );
    if (hasBoard) {
      widget.boardController.selectBoard(config.boardId);
    }
    await controller.enter();
  }

  Future<void> _openWidgetModeSettings() async {
    final controller = widget.widgetModeController;
    if (controller == null) {
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    await Navigator.of(context).push<void>(
      CupertinoPageRoute(
        builder: (_) => WidgetModeSettingsPage(
          widgetModeController: controller,
          boardController: widget.boardController,
        ),
      ),
    );
    _scheduleConflictCheck();
  }
```

`_openBoardMenu` 中 `showBoardMenu(` 调用新增两个参数：

```dart
      onEnterWidgetMode:
          widget.widgetModeController != null &&
              !widget.widgetModeController!.isActive
          ? _enterWidgetMode
          : null,
      onOpenWidgetModeSettings: widget.widgetModeController != null
          ? _openWidgetModeSettings
          : null,
```

在 `board_page.dart:1369` 的 `return Stack(` 的 `children` 末尾（`compact` 分支之后、闭括号之前）追加工具条：

```dart
                WidgetModeToolbar(controller: widget.widgetModeController),
```

- [ ] **Step 5: 验证**

```bash
flutter analyze
flutter test
```

Expected: analyze 无错误；全量测试 PASS（此时工具条与设置页文件尚未创建会编译失败——**因此 Task 6 必须与 Task 7/8 同分支按顺序执行，或先创建空实现文件**。执行顺序：先完成 Task 7 与 Task 8 的文件创建，再回来跑本步骤的验证）。

**执行顺序说明（给编排者）：** Task 6 的 Step 5 依赖 Task 7/8 的新文件。派发顺序建议：Task 7 → Task 8 → Task 6 → 集成验证，或由编排者自行合并。若子智能体独立执行 Task 6，请在 Step 5 之前先跑 `git log --oneline` 确认 Task 7/8 已合入当前分支。

- [ ] **Step 6: 提交**

```bash
git add lib/main.dart lib/app.dart lib/ui/board_page.dart lib/ui/board_menu.dart
git commit -m "feat: 桌面组件模式接入应用导航与板子菜单"
```

---

### Task 7: WidgetModeSettingsPage（设置页 UI）

**Files:**
- Create: `lib/ui/widget_mode_settings_page.dart`

- [ ] **Step 1: 实现**

`lib/ui/widget_mode_settings_page.dart` 完整内容（模式仿照 `font_settings_page.dart`）：

```dart
import 'package:flutter/cupertino.dart';

import '../domain/board.dart';
import '../state/board_controller.dart';
import '../state/widget_mode_controller.dart';
import 'fluent/fluent_flyout.dart';
import 'fluent/fluent_surface.dart';
import 'fluent/fluent_tokens.dart';

class WidgetModeSettingsPage extends StatelessWidget {
  const WidgetModeSettingsPage({
    super.key,
    required this.widgetModeController,
    required this.boardController,
  });

  final WidgetModeController widgetModeController;
  final BoardController boardController;

  static const _sizeChoices = [
    _SizeChoice(label: '小', width: 320, height: 480),
    _SizeChoice(label: '中', width: 360, height: 520),
    _SizeChoice(label: '大', width: 420, height: 600),
  ];

  @override
  Widget build(BuildContext context) {
    return CupertinoPageScaffold(
      backgroundColor: FluentColors.page,
      navigationBar: CupertinoNavigationBar(
        backgroundColor: FluentColors.page,
        border: const Border(
          bottom: BorderSide(color: FluentColors.divider, width: 1),
        ),
        leading: const CupertinoNavigationBarBackButton(
          previousPageTitle: '板子',
        ),
        middle: const Text('组件模式设置', style: FluentType.subheading),
      ),
      child: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: FluentLayout.formMaxWidth,
            ),
            child: ListenableBuilder(
              listenable: widgetModeController,
              builder: (context, _) {
                final config = widgetModeController.config;
                return ListView(
                  padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
                  children: [
                    const _SectionTitle('显示的板子'),
                    FluentSurface(
                      level: FluentSurfaceLevel.acrylic,
                      child: ListenableBuilder(
                        listenable: boardController,
                        builder: (context, _) {
                          final boards = boardController.boards;
                          return Column(
                            children: [
                              for (
                                var index = 0;
                                index < boards.length;
                                index++
                              )
                                _OptionRow(
                                  label: boards[index].name,
                                  selected: config.boardId == boards[index].id,
                                  showDivider: index < boards.length - 1,
                                  semanticLabel: '选择板子 ${boards[index].name}',
                                  onTap: () => widgetModeController
                                      .updateConfig(
                                        config.copyWith(
                                          boardId: boards[index].id,
                                        ),
                                      ),
                                ),
                            ],
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: FluentLayout.sectionGap),
                    const _SectionTitle('窗口尺寸'),
                    FluentSurface(
                      level: FluentSurfaceLevel.acrylic,
                      child: Column(
                        children: [
                          for (
                            var index = 0;
                            index < _sizeChoices.length;
                            index++
                          )
                            _OptionRow(
                              label:
                                  '${_sizeChoices[index].label}'
                                  '（${_sizeChoices[index].width.round()}×'
                                  '${_sizeChoices[index].height.round()}）',
                              selected:
                                  config.width == _sizeChoices[index].width &&
                                  config.height == _sizeChoices[index].height,
                              showDivider: index < _sizeChoices.length - 1,
                              semanticLabel:
                                  '尺寸 ${_sizeChoices[index].label}',
                              onTap: () => widgetModeController.updateConfig(
                                config.copyWith(
                                  width: _sizeChoices[index].width,
                                  height: _sizeChoices[index].height,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: FluentLayout.sectionGap),
                    const _SectionTitle('贴靠位置'),
                    FluentSurface(
                      level: FluentSurfaceLevel.acrylic,
                      child: Column(
                        children: [
                          _OptionRow(
                            label: '屏幕左侧',
                            selected: config.side == WidgetModeSide.left,
                            showDivider: true,
                            semanticLabel: '贴靠屏幕左侧',
                            onTap: () => widgetModeController.updateConfig(
                              config.copyWith(side: WidgetModeSide.left),
                            ),
                          ),
                          _OptionRow(
                            label: '屏幕右侧',
                            selected: config.side == WidgetModeSide.right,
                            showDivider: false,
                            semanticLabel: '贴靠屏幕右侧',
                            onTap: () => widgetModeController.updateConfig(
                              config.copyWith(side: WidgetModeSide.right),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: FluentLayout.sectionGap),
                    const _SectionTitle('窗口层级'),
                    FluentSurface(
                      level: FluentSurfaceLevel.acrylic,
                      child: Column(
                        children: [
                          _OptionRow(
                            label: '置底（像桌面的一部分，不遮挡其他窗口）',
                            selected: !config.floatOnTop,
                            showDivider: true,
                            semanticLabel: '窗口置底',
                            onTap: () => widgetModeController.updateConfig(
                              config.copyWith(floatOnTop: false),
                            ),
                          ),
                          _OptionRow(
                            label: '置顶（像悬浮便签，始终在最上层）',
                            selected: config.floatOnTop,
                            showDivider: false,
                            semanticLabel: '窗口置顶',
                            onTap: () => widgetModeController.updateConfig(
                              config.copyWith(floatOnTop: true),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: FluentLayout.sectionGap),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 4),
                      child: Text(
                        '提示：从板子菜单选择"桌面组件模式"即可生效，'
                        '组件模式下点击右上角 × 返回正常窗口。',
                        style: TextStyle(
                          fontSize: 12,
                          color: FluentColors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _SizeChoice {
  const _SizeChoice({
    required this.label,
    required this.width,
    required this.height,
  });

  final String label;
  final double width;
  final double height;
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(
        bottom: FluentSpacing.sm,
        left: FluentSpacing.xs,
      ),
      child: Text(
        text,
        style: FluentType.label.copyWith(color: FluentColors.textSecondary),
      ),
    );
  }
}

class _OptionRow extends StatelessWidget {
  const _OptionRow({
    required this.label,
    required this.selected,
    required this.showDivider,
    required this.semanticLabel,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool showDivider;
  final String semanticLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        FluentMenuItem(
          key: ValueKey('widget-option-$semanticLabel'),
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          semanticLabel: semanticLabel,
          onPressed: onTap,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    fontSize: 14,
                    color: FluentColors.textPrimary,
                  ),
                ),
              ),
              if (selected)
                const Icon(
                  CupertinoIcons.check_mark,
                  size: 16,
                  color: FluentColors.primary,
                ),
            ],
          ),
        ),
        if (showDivider)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: SizedBox(
              height: 1,
              child: ColoredBox(color: FluentColors.divider),
            ),
          ),
      ],
    );
  }
}
```

- [ ] **Step 2: 验证**

```bash
flutter analyze
```

Expected: `No issues found!`（若 `Board` 类型未使用导致告警，移除 `import '../domain/board.dart';`）

- [ ] **Step 3: 提交**

```bash
git add lib/ui/widget_mode_settings_page.dart
git commit -m "feat: 桌面组件模式设置页"
```

---

### Task 8: WidgetModeToolbar（工具条，TDD）

**Files:**
- Create: `lib/ui/widget_mode_toolbar.dart`
- Test: `test/ui/widget_mode_toolbar_test.dart`

- [ ] **Step 1: 写失败测试**

`test/ui/widget_mode_toolbar_test.dart` 完整内容：

```dart
import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flics_thing/data/widget_mode_config_store.dart';
import 'package:flics_thing/state/widget_mode_controller.dart';
import 'package:flics_thing/ui/fluent/fluent_theme.dart';
import 'package:flics_thing/ui/widget_mode_toolbar.dart';

import '../support/fake_system_window_port.dart';

void main() {
  late Directory temporary;
  late WidgetModeConfigStore store;
  late FakeSystemWindowPort port;
  late WidgetModeController controller;

  setUp(() {
    temporary = Directory.systemTemp.createTempSync('flics_widget_toolbar_');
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

  Future<void> pumpToolbar(WidgetTester tester) async {
    await tester.pumpWidget(
      CupertinoApp(
        theme: FluentTheme.light(),
        home: CupertinoPageScaffold(
          child: Stack(children: [WidgetModeToolbar(controller: controller)]),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('非激活状态不渲染任何内容', (tester) async {
    await pumpToolbar(tester);
    expect(find.byKey(const ValueKey('widget-mode-exit-button')), findsNothing);
  });

  testWidgets('激活后显示退出按钮，点击后退出', (tester) async {
    await pumpToolbar(tester);
    await controller.enter();
    await tester.pump();
    expect(find.byKey(const ValueKey('widget-mode-exit-button')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('widget-mode-exit-button')));
    await tester.pump();
    expect(controller.isActive, isFalse);
    expect(find.byKey(const ValueKey('widget-mode-exit-button')), findsNothing);
  });
}
```

- [ ] **Step 2: 运行测试确认失败**

```bash
flutter test test/ui/widget_mode_toolbar_test.dart
```

Expected: FAIL（`widget_mode_toolbar.dart` 不存在，编译错误）

- [ ] **Step 3: 实现**

`lib/ui/widget_mode_toolbar.dart` 完整内容：

```dart
import 'package:flutter/cupertino.dart';

import '../state/widget_mode_controller.dart';
import 'fluent/fluent_button.dart';

/// 组件模式激活时显示在窗口右上角的退出按钮；其余状态零渲染。
class WidgetModeToolbar extends StatelessWidget {
  const WidgetModeToolbar({super.key, required this.controller});

  final WidgetModeController? controller;

  @override
  Widget build(BuildContext context) {
    final controller = this.controller;
    if (controller == null) {
      return const SizedBox.shrink();
    }
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        if (!controller.isActive) {
          return const SizedBox.shrink();
        }
        return Align(
          alignment: Alignment.topRight,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: FluentIconButton(
              key: const ValueKey('widget-mode-exit-button'),
              icon: CupertinoIcons.xmark,
              size: 32,
              iconSize: 16,
              semanticLabel: '退出桌面组件模式',
              onPressed: () => controller.exit(),
            ),
          ),
        );
      },
    );
  }
}
```

- [ ] **Step 4: 运行测试确认通过**

```bash
flutter test test/ui/widget_mode_toolbar_test.dart
```

Expected: 全部 PASS（2 个测试）

- [ ] **Step 5: 提交**

```bash
git add lib/ui/widget_mode_toolbar.dart test/ui/widget_mode_toolbar_test.dart
git commit -m "feat: 组件模式退出工具条"
```

---

### Task 9: 集成验证与收尾

**Files:** 无新增；验证整个分支。

- [ ] **Step 1: 全量静态检查与测试**

```bash
flutter analyze
flutter test
```

Expected: analyze 无错误；全量测试 PASS（含原有 app_smoke_test 与全部新增测试）

- [ ] **Step 2: 手动验证清单（Windows 实机）**

```bash
flutter run -d windows
```

逐项确认：

1. 板子菜单出现"桌面组件模式"与"组件模式设置"两个新项
2. 设置页可选板子/尺寸/贴靠边/置顶置底，重启应用后配置保留
3. 点"桌面组件模式"：窗口变无边框、缩小、贴靠右边缘、从任务栏消失、沉在其他窗口下方
4. 组件模式下白板可正常编辑，右上角有 × 按钮
5. 点 ×：窗口恢复原来的标题栏、位置与尺寸，回到任务栏
6. 再次进入/退出若干次，行为一致

- [ ] **Step 3: 修复发现的问题（如有）并提交**

```bash
git add -A
git commit -m "fix: 桌面组件模式集成问题修复"
```

（若无需修复则跳过。）

- [ ] **Step 4: 确认提交历史整洁**

```bash
git log --oneline main..HEAD
```

Expected: 8 个左右独立提交，每个对应一个任务。

---

## 自查记录（编写后复核）

- 规格覆盖：设计文档 4.1 的 4 个新文件 → Task 2/3/4/5/7/8；4.2 行为流程 → Task 5/6；4.3 错误处理 → Task 5（端口异常测试）+ main.dart try/catch；4.4 测试 → 各 TDD 任务 + Task 9 手动清单
- 占位符：无 TBD/TODO；所有代码步骤含完整代码
- 类型一致性：`WidgetModeConfig`/`WindowGeometry`/`SystemWindowPort`/`WidgetModeController.updateConfig`/`enter`/`exit` 在各任务间签名一致；Fake 端口与接口签名一致
- 已知适配点：Task 4 的 window_manager 0.7.x 成员名，已限定"只改本文件"
