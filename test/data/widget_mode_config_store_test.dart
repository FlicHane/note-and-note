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
