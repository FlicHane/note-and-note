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
