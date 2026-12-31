import 'package:flutter/cupertino.dart';

import '../data/widget_mode_config_store.dart';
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
