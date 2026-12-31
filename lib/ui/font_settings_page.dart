import 'package:flutter/cupertino.dart';

import '../state/font_settings_controller.dart';
import 'fluent/fluent_flyout.dart';
import 'fluent/fluent_surface.dart';
import 'fluent/fluent_tokens.dart';

class FontSettingsPage extends StatelessWidget {
  const FontSettingsPage({super.key, required this.controller});

  final FontSettingsController controller;

  static const _fontChoices = [
    _FontChoice(label: 'Segoe UI Variable', family: 'Segoe UI Variable'),
    _FontChoice(label: '微软雅黑', family: 'Microsoft YaHei'),
    _FontChoice(label: '等线', family: 'DengXian'),
    _FontChoice(label: '宋体', family: 'SimSun'),
    _FontChoice(label: '楷体', family: 'KaiTi'),
    _FontChoice(label: 'Segoe UI', family: 'Segoe UI'),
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
        middle: const Text('字体设置', style: FluentType.subheading),
      ),
      child: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: FluentLayout.formMaxWidth,
            ),
            child: ListenableBuilder(
              listenable: controller,
              builder: (context, _) {
                final settings = controller.settings;
                return ListView(
                  padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
                  children: [
                    const _SectionTitle('字体类型'),
                    FluentSurface(
                      level: FluentSurfaceLevel.acrylic,
                      child: Column(
                        children: [
                          for (
                            var index = 0;
                            index < _fontChoices.length;
                            index++
                          )
                            _FontOptionRow(
                              choice: _fontChoices[index],
                              selected:
                                  settings.fontFamily ==
                                  _fontChoices[index].family,
                              showDivider: index < _fontChoices.length - 1,
                              onTap: () =>
                                  controller.setFontFamily(
                                    _fontChoices[index].family,
                                  ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: FluentLayout.sectionGap),
                    Row(
                      children: [
                        const Expanded(child: _SectionTitle('字号')),
                        Text(
                          '${settings.fontSize.round()}',
                          key: const ValueKey('font-size-value'),
                          style: FluentType.bodyLarge.copyWith(
                            color: FluentColors.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    FluentSurface(
                      level: FluentSurfaceLevel.acrylic,
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      child: Column(
                        children: [
                          CupertinoSlider(
                            key: const ValueKey('font-size-slider'),
                            value: settings.fontSize,
                            min: 12,
                            max: 22,
                            divisions: 10,
                            activeColor: FluentColors.primary,
                            onChanged: controller.setFontSize,
                          ),
                          const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 6),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  '小',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: FluentColors.textSecondary,
                                  ),
                                ),
                                Text(
                                  '大',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: FluentColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: FluentLayout.sectionGap),
                    const _SectionTitle('预览'),
                    FluentSurface(
                      level: FluentSurfaceLevel.acrylic,
                      padding: const EdgeInsets.all(FluentSpacing.xl),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '随手记下此刻的想法。',
                            style: TextStyle(
                              fontFamily: settings.fontFamily,
                              fontFamilyFallback: FluentType.fontFallback,
                              fontSize: 20,
                              fontWeight: FontWeight.w600,
                              height: 1.35,
                              color: FluentColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: FluentSpacing.sm),
                          Text(
                            '点击卡片即可编辑，拖动卡片随意摆放。',
                            style: TextStyle(
                              fontFamily: settings.fontFamily,
                              fontFamilyFallback: FluentType.fontFallback,
                              fontSize: 14,
                              height: 1.55,
                              color: FluentColors.textSecondary,
                            ),
                          ),
                        ],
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

class _FontChoice {
  const _FontChoice({required this.label, required this.family});

  final String label;
  final String family;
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

class _FontOptionRow extends StatelessWidget {
  const _FontOptionRow({
    required this.choice,
    required this.selected,
    required this.showDivider,
    required this.onTap,
  });

  final _FontChoice choice;
  final bool selected;
  final bool showDivider;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        FluentMenuItem(
          key: ValueKey('font-option-${choice.family}'),
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          semanticLabel: choice.label,
          onPressed: onTap,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  choice.label,
                  style: TextStyle(
                    fontFamily: choice.family,
                    fontFamilyFallback: FluentType.fontFallback,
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
