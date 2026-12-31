import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import 'fluent_focus_ring.dart';

class FluentInteractionState {
  const FluentInteractionState({
    required this.hovered,
    required this.focused,
    required this.pressed,
    required this.enabled,
  });

  final bool hovered;
  final bool focused;
  final bool pressed;
  final bool enabled;
}

typedef FluentInteractionBuilder =
    Widget Function(BuildContext context, FluentInteractionState state);

/// 给自绘控件统一加上 hover、按下、键盘激活与焦点环。
class FluentInteractive extends StatefulWidget {
  const FluentInteractive({
    super.key,
    required this.builder,
    required this.onTap,
    this.onDoubleTap,
    this.focusNode,
    this.autofocus = false,
    this.cursor,
    this.semanticLabel,
    this.semanticButton = true,
    this.ringRadius = 2,
    this.showFocusRing = true,
  });

  final FluentInteractionBuilder builder;
  final VoidCallback? onTap;
  final VoidCallback? onDoubleTap;
  final FocusNode? focusNode;
  final bool autofocus;
  final MouseCursor? cursor;
  final String? semanticLabel;
  final bool semanticButton;
  final double ringRadius;
  final bool showFocusRing;

  @override
  State<FluentInteractive> createState() => _FluentInteractiveState();
}

class _FluentInteractiveState extends State<FluentInteractive> {
  bool _hovered = false;
  bool _focused = false;
  bool _pressed = false;

  bool get _enabled => widget.onTap != null || widget.onDoubleTap != null;

  void _setPressed(bool value) {
    if (mounted && _pressed != value) {
      setState(() => _pressed = value);
    }
  }

  void _setHovered(bool value) {
    if (mounted && _hovered != value) {
      setState(() => _hovered = value);
    }
  }

  void _setFocused(bool value) {
    if (mounted && _focused != value) {
      setState(() => _focused = value);
    }
  }

  @override
  void didUpdateWidget(covariant FluentInteractive oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_enabled) {
      _hovered = false;
      _focused = false;
      _pressed = false;
    } else if (oldWidget.onTap == null && oldWidget.onDoubleTap == null) {
      _pressed = false;
    }
  }

  void _activate() {
    widget.onTap?.call();
    if (widget.onTap == null) {
      widget.onDoubleTap?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = FluentInteractionState(
      hovered: _hovered && _enabled,
      focused: _focused && _enabled,
      pressed: _pressed && _enabled,
      enabled: _enabled,
    );
    Widget content = widget.builder(context, state);
    content = FluentFocusRing(
      visible: widget.showFocusRing && state.focused,
      radius: widget.ringRadius,
      child: content,
    );
    if (widget.semanticButton) {
      content = Semantics(
        button: true,
        enabled: _enabled,
        label: widget.semanticLabel,
        onTap: widget.onTap ?? widget.onDoubleTap,
        child: content,
      );
    }
    return FocusableActionDetector(
      enabled: _enabled,
      focusNode: widget.focusNode,
      autofocus: widget.autofocus,
      mouseCursor: _enabled
          ? (widget.cursor ?? SystemMouseCursors.click)
          : SystemMouseCursors.basic,
      onShowHoverHighlight: _setHovered,
      onShowFocusHighlight: _setFocused,
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.numpadEnter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
      },
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            _activate();
            return null;
          },
        ),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: _enabled ? (_) => _setPressed(true) : null,
        onTapUp: _enabled ? (_) => _setPressed(false) : null,
        onTapCancel: _enabled ? () => _setPressed(false) : null,
        onTap: widget.onTap,
        onDoubleTap: widget.onDoubleTap,
        child: content,
      ),
    );
  }
}
