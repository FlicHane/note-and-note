import 'package:flutter/cupertino.dart';

import 'fluent/fluent_button.dart';
import 'fluent/fluent_surface.dart';
import 'fluent/fluent_tokens.dart';

/// 组件模式下的悬浮工具条：提供退出组件模式与打开组件设置的入口。
///
/// 置于 [BoardPage] 之上且仅在组件模式激活时显示，样式沿用 Fluent 表面 token，
/// 不引入额外状态管理。
class WidgetModeToolbar extends StatelessWidget {
  const WidgetModeToolbar({
    super.key,
    required this.onExit,
    required this.onOpenSettings,
    this.isExitBusy = false,
  });

  final VoidCallback onExit;
  final VoidCallback onOpenSettings;
  final bool isExitBusy;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      right: FluentSpacing.sm,
      bottom: FluentSpacing.sm,
      child: Semantics(
        label: '组件模式工具条',
        container: true,
        child: FluentSurface(
          level: FluentSurfaceLevel.flyout,
          padding: const EdgeInsets.symmetric(
            horizontal: FluentSpacing.xs,
            vertical: FluentSpacing.xs,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              FluentIconButton(
                key: const ValueKey('widget-mode-settings-button'),
                icon: CupertinoIcons.slider_horizontal_3,
                iconSize: 18,
                size: 32,
                semanticLabel: '组件设置',
                onPressed: onOpenSettings,
              ),
              const SizedBox(width: FluentSpacing.xs),
              FluentIconButton(
                key: const ValueKey('widget-mode-exit-button'),
                icon: CupertinoIcons.xmark,
                iconSize: 18,
                size: 32,
                semanticLabel: isExitBusy ? '正在退出组件模式' : '退出组件模式',
                onPressed: isExitBusy ? null : onExit,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
