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
    expect(
      find.byKey(const ValueKey('widget-mode-exit-button')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('widget-mode-exit-button')));
    await tester.pump();
    expect(controller.isActive, isFalse);
    expect(find.byKey(const ValueKey('widget-mode-exit-button')), findsNothing);
  });
}
