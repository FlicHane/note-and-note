import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flics_thing/ui/widget_mode_toolbar.dart';

void main() {
  testWidgets('组件模式工具条提供设置和退出回调', (tester) async {
    var exitTapped = 0;
    var settingsTapped = 0;
    await tester.pumpWidget(
      CupertinoApp(
        home: Center(
          child: WidgetModeToolbar(
            onExit: () => exitTapped++,
            onOpenSettings: () => settingsTapped++,
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('widget-mode-exit-button')));
    await tester.tap(find.byKey(const ValueKey('widget-mode-settings-button')));

    expect(exitTapped, 1);
    expect(settingsTapped, 1);
  });
}
