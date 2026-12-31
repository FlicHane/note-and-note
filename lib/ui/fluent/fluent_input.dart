import 'package:flutter/cupertino.dart';

import 'fluent_focus_ring.dart';
import 'fluent_tokens.dart';

/// Fluent 输入框：白底、1px #D1D1D1 描边、2px 圆角，底部预留强调线空间。
///
/// 聚焦时描边变主蓝、强调线升到 2px，外面再画 2px 焦点环；盒子尺寸不变。
class FluentInput extends StatefulWidget {
  const FluentInput({
    super.key,
    this.fieldKey,
    this.controller,
    this.focusNode,
    this.autofocus = false,
    this.placeholder,
    this.minLines,
    this.maxLines = 1,
    this.obscureText = false,
    this.enabled = true,
    this.readOnly = false,
    this.style,
    this.prefix,
    this.textAlign = TextAlign.start,
    this.onChanged,
    this.onSubmitted,
    this.showFocusRing = true,
  });

  /// 挂到内部 `CupertinoTextField` 上的 key，便于测试定位输入框。
  final Key? fieldKey;
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final bool autofocus;
  final String? placeholder;
  final int? minLines;
  final int? maxLines;
  final bool obscureText;
  final bool enabled;
  final bool readOnly;
  final TextStyle? style;
  final Widget? prefix;
  final TextAlign textAlign;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final bool showFocusRing;

  @override
  State<FluentInput> createState() => _FluentInputState();
}

class _FluentInputState extends State<FluentInput> {
  FocusNode? _ownFocusNode;
  bool _focused = false;

  FocusNode get _focusNode =>
      widget.focusNode ?? (_ownFocusNode ??= FocusNode());

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_handleFocusChange);
  }

  @override
  void didUpdateWidget(covariant FluentInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      (oldWidget.focusNode ?? _ownFocusNode)?.removeListener(
        _handleFocusChange,
      );
      _focusNode.addListener(_handleFocusChange);
      _focused = _focusNode.hasFocus;
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_handleFocusChange);
    _ownFocusNode?.dispose();
    super.dispose();
  }

  void _handleFocusChange() {
    if (!mounted) {
      return;
    }
    final focused = _focusNode.hasFocus;
    if (focused != _focused) {
      setState(() => _focused = focused);
    }
  }

  @override
  Widget build(BuildContext context) {
    final duration = FluentMotion.of(context, FluentMotion.standard);
    final focused = _focused && widget.enabled;
    final baseStyle = widget.style ?? FluentType.body;
    final textStyle = baseStyle.copyWith(
      color: widget.enabled
          ? FluentColors.textPrimary
          : FluentColors.textDisabled,
    );
    final placeholderStyle = FluentType.body.copyWith(
      color: FluentColors.textDisabled,
    );

    Widget field = CupertinoTextField(
      key: widget.fieldKey,
      controller: widget.controller,
      focusNode: _focusNode,
      autofocus: widget.autofocus,
      placeholder: widget.placeholder,
      placeholderStyle: placeholderStyle,
      minLines: widget.minLines,
      maxLines: widget.maxLines,
      obscureText: widget.obscureText,
      enabled: widget.enabled,
      readOnly: widget.readOnly,
      style: textStyle,
      padding: EdgeInsets.fromLTRB(widget.prefix == null ? 12 : 4, 8, 12, 8),
      decoration: null,
      cursorColor: FluentColors.primary,
      textAlign: widget.textAlign,
      onChanged: widget.onChanged,
      onSubmitted: widget.onSubmitted,
    );

    return FluentFocusRing(
      visible: focused && widget.showFocusRing,
      radius: FluentRadius.control,
      child: AnimatedContainer(
        duration: duration,
        curve: FluentMotion.curve,
        decoration: BoxDecoration(
          color: widget.enabled ? FluentColors.white : FluentColors.page,
          borderRadius: BorderRadius.circular(FluentRadius.control),
          border: Border.all(
            color: focused ? FluentColors.borderHover : FluentColors.border,
            width: 1,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (widget.prefix != null)
                  Padding(
                    padding: const EdgeInsets.only(left: 10, right: 2),
                    child: IconTheme.merge(
                      data: IconThemeData(
                        color: focused
                            ? FluentColors.primary
                            : FluentColors.textSecondary,
                        size: 16,
                      ),
                      child: widget.prefix!,
                    ),
                  ),
                Expanded(child: field),
              ],
            ),
            const SizedBox(height: 2),
          ],
        ),
      ),
    );
  }
}
