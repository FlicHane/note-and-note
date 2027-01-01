import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';

import '../domain/card.dart';
import 'app_palette.dart';
import 'fluent/fluent_button.dart';
import 'fluent/fluent_flyout.dart';
import 'fluent/fluent_interaction.dart';
import 'fluent/fluent_tokens.dart';

class CardSizePatch {
  const CardSizePatch({this.width, this.height});

  final double? width;
  final double? height;
}

enum _CardMenuAction { toggleKind, fitToText, delete }

const double _cardHorizontalPadding = 8;
const double _cardVerticalPadding = 5;
const double _cardMinHeight = 32;
const double _todoSlotWidth = 32;
const double _dragSlotWidth = 20;

class CardWidget extends StatefulWidget {
  const CardWidget({
    super.key,
    required this.card,
    this.minWidth = 24,
    this.maxWidth = 420,
    this.maxHeight = 640,
    this.previewMaxLines,
    this.gestureScale = 1,
    this.autoEdit = false,
    this.interactive = true,
    this.onTap,
    this.highlighted = false,
    this.isParent = false,
    this.dragging = false,
    this.liftOnHover = true,
    this.dragHandle,
    this.onToggleDone,
    this.onDelete,
    this.onFitToText,
    this.onSetKind,
    this.onCommitText,
    this.onEditingChanged,
    this.onResize,
    this.onSizeChanged,
  });

  final Card card;
  final double minWidth;
  final double maxWidth;
  final double maxHeight;
  final int? previewMaxLines;
  final double gestureScale;
  final bool autoEdit;
  final bool interactive;
  final VoidCallback? onTap;
  final bool highlighted;
  final bool isParent;
  final bool dragging;
  final bool liftOnHover;
  final Widget? dragHandle;
  final VoidCallback? onToggleDone;
  final VoidCallback? onDelete;
  final VoidCallback? onFitToText;
  final ValueChanged<CardKind>? onSetKind;
  final ValueChanged<String>? onCommitText;
  final ValueChanged<bool>? onEditingChanged;
  final ValueChanged<CardSizePatch>? onResize;
  final ValueChanged<Size>? onSizeChanged;

  @override
  State<CardWidget> createState() => _CardWidgetState();
}

class _CardWidgetState extends State<CardWidget> {
  final GlobalKey _shellKey = GlobalKey();
  late final TextEditingController _textController;
  late final FocusNode _focusNode;
  bool _editing = false;
  bool _committing = false;
  bool _hovered = false;
  bool _suppressTextChange = false;
  int? _tapPointer;
  Offset? _tapStartPosition;
  bool _tapMoved = false;
  Size? _resizeStartSize;
  double? _resizePreviewWidth;
  double? _resizePreviewHeight;
  bool _resizeHorizontal = false;
  bool _resizeVertical = false;
  Size? _lastReportedSize;
  double? _lastLayoutWidth;
  double? _lastLayoutHeight;

  @override
  void initState() {
    super.initState();
    _textController = TextEditingController(text: widget.card.text);
    _textController.addListener(_handleTextChanged);
    _focusNode = FocusNode();
    _focusNode.addListener(_handleFocusChange);
    if (widget.autoEdit && widget.interactive) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _startEditing());
    }
  }

  @override
  void didUpdateWidget(covariant CardWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_editing && oldWidget.card.text != widget.card.text) {
      _setControllerText(widget.card.text);
    }
    if (widget.autoEdit &&
        !oldWidget.autoEdit &&
        !_editing &&
        widget.interactive) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _startEditing());
    }
  }

  @override
  void dispose() {
    _textController.removeListener(_handleTextChanged);
    _focusNode.removeListener(_handleFocusChange);
    _focusNode.dispose();
    _textController.dispose();
    super.dispose();
  }

  void _setControllerText(String text) {
    _suppressTextChange = true;
    _textController.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    _suppressTextChange = false;
  }

  void _handleTextChanged() {
    if (mounted && _editing && !_suppressTextChange) {
      setState(() {});
    }
  }

  void _setHovered(bool value) {
    if (mounted && _hovered != value) {
      setState(() => _hovered = value);
    }
  }

  void _clearTapPointer() {
    _tapPointer = null;
    _tapStartPosition = null;
    _tapMoved = false;
  }

  void _handleTapPointerDown(PointerDownEvent event) {
    if (widget.onTap == null || (event.buttons & kPrimaryButton) == 0) {
      return;
    }
    if (_tapPointer != null) {
      _clearTapPointer();
      return;
    }
    _tapPointer = event.pointer;
    _tapStartPosition = event.position;
    _tapMoved = false;
  }

  void _handleTapPointerMove(PointerMoveEvent event) {
    if (event.pointer != _tapPointer || _tapMoved) {
      return;
    }
    final start = _tapStartPosition;
    if (start != null && (event.position - start).distance > kTouchSlop) {
      _tapMoved = true;
    }
  }

  void _handleTapPointerUp(PointerUpEvent event) {
    if (event.pointer != _tapPointer) {
      return;
    }
    final shouldTap = !_tapMoved;
    _clearTapPointer();
    if (shouldTap) {
      widget.onTap?.call();
    }
  }

  void _handleTapPointerCancel(PointerCancelEvent event) {
    if (event.pointer == _tapPointer) {
      _clearTapPointer();
    }
  }

  void _startEditing() {
    if (!mounted || !widget.interactive || _editing) {
      return;
    }
    _setControllerText(widget.card.text);
    setState(() => _editing = true);
    widget.onEditingChanged?.call(true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _editing) {
        _focusNode.requestFocus();
      }
    });
  }

  void _handleFocusChange() {
    if (!_focusNode.hasFocus && _editing) {
      _commitEditing();
    }
  }

  void _commitEditing() {
    if (!_editing || _committing) {
      return;
    }
    _committing = true;
    try {
      var text = _textController.text;
      if (text.trim().isEmpty && widget.card.text.isNotEmpty) {
        text = widget.card.text;
      }
      _setControllerText(text);
      setState(() => _editing = false);
      widget.onEditingChanged?.call(false);
      if (_focusNode.hasFocus) {
        _focusNode.unfocus();
      }
      widget.onCommitText?.call(text);
    } finally {
      _committing = false;
    }
  }

  void _cancelEditing() {
    if (!_editing || _committing) {
      return;
    }
    final original = widget.card.text;
    _setControllerText(original);
    setState(() => _editing = false);
    widget.onEditingChanged?.call(false);
    if (_focusNode.hasFocus) {
      _focusNode.unfocus();
    }
    if (original.isEmpty) {
      widget.onCommitText?.call(original);
    }
  }

  KeyEventResult _handleEditorKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent || !_editing) {
      return KeyEventResult.ignored;
    }
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      _cancelEditing();
      return KeyEventResult.handled;
    }
    final confirm =
        event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter;
    if (confirm &&
        (HardwareKeyboard.instance.isControlPressed ||
            HardwareKeyboard.instance.isMetaPressed)) {
      _commitEditing();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Future<void> _openContextMenu(Offset globalPosition) async {
    if (!widget.interactive) {
      return;
    }
    final canToggleKind = widget.onSetKind != null;
    final canFitToText = widget.onFitToText != null;
    final canDelete = widget.onDelete != null;
    if (!canToggleKind && !canFitToText && !canDelete) {
      return;
    }
    final action = await showGeneralDialog<_CardMenuAction>(
      context: context,
      barrierDismissible: true,
      barrierLabel: '关闭卡片菜单',
      barrierColor: const Color(0x01000000),
      transitionDuration: FluentMotion.fast,
      pageBuilder: (dialogContext, animation, secondaryAnimation) {
        final overlay = Overlay.of(
          context,
          rootOverlay: true,
        ).context.findRenderObject();
        final overlaySize = overlay is RenderBox
            ? overlay.size
            : MediaQuery.sizeOf(context);
        final local = overlay is RenderBox
            ? overlay.globalToLocal(globalPosition)
            : globalPosition;
        const menuWidth = 176.0;
        const menuPadding = 8.0;
        const menuItemHeight = 36.0;
        final itemCount =
            (canToggleKind ? 1 : 0) +
            (canFitToText ? 1 : 0) +
            (canDelete ? 1 : 0);
        final dividerCount = itemCount > 1 ? itemCount - 1 : 0;
        final menuHeight =
            menuPadding * 2 + menuItemHeight * itemCount + dividerCount * 9.0;
        final left = local.dx
            .clamp(8.0, math.max(8.0, overlaySize.width - menuWidth - 8))
            .toDouble();
        final top = local.dy
            .clamp(8.0, math.max(8.0, overlaySize.height - menuHeight - 8))
            .toDouble();
        return Stack(
          children: [
            Positioned(
              left: left,
              top: top,
              child: _CardContextMenu(
                width: menuWidth,
                cardId: widget.card.id,
                canToggleKind: canToggleKind,
                canFitToText: canFitToText,
                canDelete: canDelete,
                isTodo: widget.card.kind == CardKind.todo,
                onToggleKind: () =>
                    Navigator.of(dialogContext).pop(_CardMenuAction.toggleKind),
                onFitToText: () =>
                    Navigator.of(dialogContext).pop(_CardMenuAction.fitToText),
                onDelete: () =>
                    Navigator.of(dialogContext).pop(_CardMenuAction.delete),
              ),
            ),
          ],
        );
      },
    );
    if (!mounted || action == null) {
      return;
    }
    switch (action) {
      case _CardMenuAction.toggleKind:
        widget.onSetKind?.call(
          widget.card.kind == CardKind.todo ? CardKind.plain : CardKind.todo,
        );
      case _CardMenuAction.fitToText:
        widget.onFitToText?.call();
      case _CardMenuAction.delete:
        widget.onDelete?.call();
    }
  }

  void _startResize({required bool horizontal, required bool vertical}) {
    if (HardwareKeyboard.instance.isControlPressed) {
      return;
    }
    final renderObject = _shellKey.currentContext?.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.hasSize) {
      return;
    }
    _resizeStartSize = renderObject.size;
    _resizePreviewWidth = null;
    _resizePreviewHeight = null;
    _resizeHorizontal = horizontal;
    _resizeVertical = vertical;
  }

  void _updateResize(Offset delta) {
    final start = _resizeStartSize;
    if (start == null) {
      return;
    }
    final scale = widget.gestureScale > 0 ? widget.gestureScale : 1.0;
    final localDelta = delta / scale;
    final maximumWidth = math.max(widget.minWidth, widget.maxWidth);
    final text = _editing ? _textController.text : widget.card.text;
    setState(() {
      if (_resizeHorizontal) {
        final width = _resizePreviewWidth ?? start.width;
        _resizePreviewWidth = (width + localDelta.dx)
            .clamp(widget.minWidth, maximumWidth)
            .toDouble();
      }
      final effectiveWidth =
          (_resizePreviewWidth ??
                  widget.card.width ??
                  _measureAutoWidth(context, text))
              .clamp(widget.minWidth, maximumWidth)
              .toDouble();
      final minHeight = _measureContentMinHeight(context, text, effectiveWidth);
      if (_resizeVertical) {
        final height = _resizePreviewHeight ?? start.height;
        final maximumHeight = math.max(widget.maxHeight, minHeight);
        _resizePreviewHeight = (height + localDelta.dy)
            .clamp(minHeight, maximumHeight)
            .toDouble();
      }
    });
  }

  void _finishResize() {
    if (_resizeStartSize == null) {
      return;
    }
    final width = _resizeHorizontal ? _resizePreviewWidth : null;
    var height = _resizeVertical ? _resizePreviewHeight : null;
    if (height == null && widget.card.height != null) {
      final text = _editing ? _textController.text : widget.card.text;
      final maximumWidth = math.max(widget.minWidth, widget.maxWidth);
      final finalWidth =
          (_resizePreviewWidth ??
                  widget.card.width ??
                  _measureAutoWidth(context, text))
              .clamp(widget.minWidth, maximumWidth)
              .toDouble();
      final needed = _measureContentMinHeight(context, text, finalWidth);
      if (needed > widget.card.height!) {
        height = needed;
      }
    }
    setState(() {
      _resizeStartSize = null;
      _resizePreviewWidth = null;
      _resizePreviewHeight = null;
      _resizeHorizontal = false;
      _resizeVertical = false;
    });
    if (width != null || height != null) {
      widget.onResize?.call(CardSizePatch(width: width, height: height));
    }
  }

  void _cancelResize() {
    if (_resizeStartSize == null) {
      return;
    }
    setState(() {
      _resizeStartSize = null;
      _resizePreviewWidth = null;
      _resizePreviewHeight = null;
      _resizeHorizontal = false;
      _resizeVertical = false;
    });
  }

  void _scheduleSizeReport() {
    final callback = widget.onSizeChanged;
    if (callback == null) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      final renderObject = _shellKey.currentContext?.findRenderObject();
      if (renderObject is! RenderBox || !renderObject.hasSize) {
        return;
      }
      if (_lastReportedSize == renderObject.size) {
        return;
      }
      _lastReportedSize = renderObject.size;
      callback(renderObject.size);
    });
  }

  double _measureAutoWidth(BuildContext context, String text) {
    final textStyle = DefaultTextStyle.of(
      context,
    ).style.merge(FluentType.cardText);
    final previewMaxLines = _editing ? null : widget.previewMaxLines;
    final painter = TextPainter(
      text: TextSpan(text: text.isEmpty ? '写点什么…' : text, style: textStyle),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: previewMaxLines,
      ellipsis: previewMaxLines == null ? null : '…',
    )..layout();
    final chrome =
        _cardHorizontalPadding * 2 +
        (widget.card.kind == CardKind.todo ? _todoSlotWidth : 0.0) +
        (widget.dragHandle != null ? _dragSlotWidth : 0.0);
    final minimum = _editing
        ? math.max(120.0, widget.minWidth)
        : widget.minWidth;
    final maximum = math.max(minimum, widget.maxWidth);
    return (painter.width.ceilToDouble() + chrome)
        .clamp(minimum, maximum)
        .toDouble();
  }

  double _measureContentMinHeight(
    BuildContext context,
    String text,
    double cardWidth,
  ) {
    final textStyle = DefaultTextStyle.of(
      context,
    ).style.merge(FluentType.cardText);
    final previewMaxLines = _editing ? null : widget.previewMaxLines;
    final chrome =
        _cardHorizontalPadding * 2 +
        (widget.card.kind == CardKind.todo ? _todoSlotWidth : 0.0) +
        (widget.dragHandle != null ? _dragSlotWidth : 0.0);
    final contentWidth = math.max(1.0, cardWidth - chrome);
    final painter = TextPainter(
      text: TextSpan(text: text.isEmpty ? ' ' : text, style: textStyle),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: previewMaxLines,
      ellipsis: previewMaxLines == null ? null : '…',
    )..layout(maxWidth: contentWidth);
    return math.max(
      _cardMinHeight,
      painter.height.ceilToDouble() + _cardVerticalPadding * 2,
    );
  }

  @override
  Widget build(BuildContext context) {
    final displayText = _editing ? _textController.text : widget.card.text;
    final autoWidth = _measureAutoWidth(context, displayText);
    final maximumWidth = math.max(widget.minWidth, widget.maxWidth);
    final width = (_resizePreviewWidth ?? widget.card.width ?? autoWidth)
        .clamp(widget.minWidth, maximumWidth)
        .toDouble();
    final minContentHeight = _measureContentMinHeight(
      context,
      displayText,
      width,
    );
    final rawHeight = _resizePreviewHeight ?? widget.card.height;
    final height = _editing || rawHeight == null
        ? null
        : math.max(rawHeight, minContentHeight);
    final fixedHeight = height != null;
    final isDone = widget.card.done && widget.card.kind == CardKind.todo;
    final resizable =
        widget.interactive && widget.onResize != null && !_editing;
    final canOpenMenu =
        widget.interactive &&
        (widget.onDelete != null ||
            widget.onFitToText != null ||
            widget.onSetKind != null);

    final interactive = widget.interactive;
    final hovered = interactive && _hovered && !_editing;
    final dragging = interactive && widget.dragging;
    final resizing = _resizeStartSize != null;
    final sizeChanged =
        _lastLayoutWidth != null &&
        (_lastLayoutWidth != width || _lastLayoutHeight != height);
    final motionDuration =
        _editing ||
            resizing ||
            sizeChanged ||
            _resizePreviewWidth != null ||
            _resizePreviewHeight != null
        ? Duration.zero
        : FluentMotion.of(context, FluentMotion.fast);
    _lastLayoutWidth = width;
    _lastLayoutHeight = height;

    final Color fill;
    if (widget.highlighted) {
      fill = AppPalette.noteFillActive;
    } else if (widget.card.isDeleted) {
      fill = AppPalette.panel;
    } else if (isDone) {
      fill = hovered || dragging
          ? AppPalette.noteFillDoneHover
          : AppPalette.noteFillDone;
    } else if (_editing || dragging) {
      fill = AppPalette.noteFillActive;
    } else if (hovered) {
      fill = AppPalette.noteFillHover;
    } else {
      fill = AppPalette.noteFill;
    }

    const quietLine = BorderSide(color: AppPalette.line, width: 0);
    const activeLine = BorderSide(color: AppPalette.accent, width: 0);
    final Border border;
    if (widget.highlighted) {
      border = const Border(
        top: activeLine,
        right: activeLine,
        bottom: activeLine,
        left: BorderSide(color: AppPalette.accent, width: 3),
      );
    } else if (_editing) {
      border = const Border(
        top: quietLine,
        right: quietLine,
        bottom: BorderSide(color: AppPalette.accent, width: 2),
        left: quietLine,
      );
    } else if (widget.isParent) {
      border = const Border(
        top: quietLine,
        right: quietLine,
        bottom: BorderSide(color: AppPalette.parentBorder, width: 2),
        left: quietLine,
      );
    } else {
      border = const Border.fromBorderSide(quietLine);
    }

    Widget shell = MouseRegion(
      onEnter: interactive ? (_) => _setHovered(true) : null,
      onExit: interactive ? (_) => _setHovered(false) : null,
      child: AnimatedContainer(
        key: _shellKey,
        duration: motionDuration,
        curve: FluentMotion.curve,
        width: width,
        height: height,
        constraints: const BoxConstraints(minHeight: _cardMinHeight),
        padding: const EdgeInsets.symmetric(
          horizontal: _cardHorizontalPadding,
          vertical: _cardVerticalPadding,
        ),
        decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.zero),
        foregroundDecoration: BoxDecoration(border: border),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            if (widget.dragHandle != null)
              SizedBox(
                width: _dragSlotWidth,
                height: _cardMinHeight,
                child: Center(child: widget.dragHandle),
              ),
            if (widget.card.kind == CardKind.todo)
              if (widget.interactive)
                SizedBox(
                  width: _todoSlotWidth,
                  height: _cardMinHeight,
                  child: Center(
                    child: FluentIconButton(
                      key: ValueKey('card-check-${widget.card.id}'),
                      icon: widget.card.done
                          ? CupertinoIcons.check_mark_circled_solid
                          : CupertinoIcons.circle,
                      size: 32,
                      iconSize: 18,
                      color: widget.card.done ? AppPalette.success : null,
                      semanticLabel: widget.card.done ? '标记为未完成' : '标记为已完成',
                      onPressed: widget.onToggleDone,
                    ),
                  ),
                )
              else
                const SizedBox(
                  width: _todoSlotWidth,
                  height: _cardMinHeight,
                  child: Center(
                    child: Icon(
                      CupertinoIcons.circle,
                      size: 18,
                      color: AppPalette.muted,
                    ),
                  ),
                ),
            Expanded(
              child: ClipRect(
                child: SingleChildScrollView(
                  primary: false,
                  physics: fixedHeight
                      ? const ClampingScrollPhysics()
                      : const NeverScrollableScrollPhysics(),
                  padding: EdgeInsets.zero,
                  child: _buildContent(),
                ),
              ),
            ),
          ],
        ),
      ),
    );

    _scheduleSizeReport();

    if (canOpenMenu) {
      shell = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onSecondaryTapDown: (details) =>
            _openContextMenu(details.globalPosition),
        child: shell,
      );
    }

    if (widget.onTap != null) {
      shell = Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _handleTapPointerDown,
        onPointerMove: _handleTapPointerMove,
        onPointerUp: _handleTapPointerUp,
        onPointerCancel: _handleTapPointerCancel,
        child: shell,
      );
    }

    if (!resizable) {
      return shell;
    }

    final showResizeAffordance = hovered || resizing;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        shell,
        Positioned(
          right: -4,
          top: 14,
          bottom: 14,
          width: 10,
          child: MouseRegion(
            cursor: SystemMouseCursors.resizeRight,
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onHorizontalDragStart: (_) =>
                  _startResize(horizontal: true, vertical: false),
              onHorizontalDragUpdate: (details) => _updateResize(details.delta),
              onHorizontalDragEnd: (_) => _finishResize(),
              onHorizontalDragCancel: _cancelResize,
              child: Center(
                child: AnimatedOpacity(
                  opacity: showResizeAffordance ? 1 : 0,
                  duration: motionDuration,
                  child: Container(
                    width: 1.5,
                    height: 12,
                    decoration: BoxDecoration(
                      color: AppPalette.accent.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(0.75),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          left: 14,
          right: 14,
          bottom: -4,
          height: 10,
          child: MouseRegion(
            cursor: SystemMouseCursors.resizeDown,
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onVerticalDragStart: (_) =>
                  _startResize(horizontal: false, vertical: true),
              onVerticalDragUpdate: (details) => _updateResize(details.delta),
              onVerticalDragEnd: (_) => _finishResize(),
              onVerticalDragCancel: _cancelResize,
              child: Center(
                child: AnimatedOpacity(
                  opacity: showResizeAffordance ? 1 : 0,
                  duration: motionDuration,
                  child: Container(
                    width: 12,
                    height: 1.5,
                    decoration: BoxDecoration(
                      color: AppPalette.accent.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(0.75),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          right: -2,
          bottom: -2,
          width: 18,
          height: 18,
          child: MouseRegion(
            cursor: SystemMouseCursors.resizeUpLeftDownRight,
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onPanStart: (_) => _startResize(horizontal: true, vertical: true),
              onPanUpdate: (details) => _updateResize(details.delta),
              onPanEnd: (_) => _finishResize(),
              onPanCancel: _cancelResize,
              child: Align(
                alignment: Alignment.bottomRight,
                child: Padding(
                  padding: const EdgeInsets.only(right: 3, bottom: 3),
                  child: AnimatedOpacity(
                    opacity: showResizeAffordance ? 1 : 0,
                    duration: motionDuration,
                    child: SizedBox(
                      width: 5,
                      height: 5,
                      child: Stack(
                        children: [
                          Positioned(
                            right: 0,
                            bottom: 1.5,
                            child: Container(
                              width: 4,
                              height: 1.5,
                              color: AppPalette.accent.withValues(alpha: 0.55),
                            ),
                          ),
                          Positioned(
                            right: 1.5,
                            bottom: 0,
                            child: Container(
                              width: 1.5,
                              height: 4,
                              color: AppPalette.accent.withValues(alpha: 0.55),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildContent() {
    if (_editing) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Focus(
            canRequestFocus: false,
            onKeyEvent: _handleEditorKeyEvent,
            child: CupertinoTextField(
              key: ValueKey('card-editor-${widget.card.id}'),
              controller: _textController,
              focusNode: _focusNode,
              maxLines: null,
              minLines: 1,
              keyboardType: TextInputType.multiline,
              textInputAction: TextInputAction.newline,
              placeholder: '写点什么…',
              placeholderStyle: FluentType.cardText.copyWith(
                color: AppPalette.muted.withValues(alpha: 0.72),
              ),
              style: FluentType.cardText.copyWith(color: AppPalette.ink),
              padding: EdgeInsets.zero,
              decoration: null,
              cursorColor: AppPalette.accent,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Ctrl+Enter',
                    maxLines: 1,
                    softWrap: false,
                    style: FluentType.caption.copyWith(
                      color: AppPalette.muted.withValues(alpha: 0.78),
                    ),
                  ),
                ),
              ),
              FluentButton(
                key: ValueKey('card-finish-${widget.card.id}'),
                variant: FluentButtonVariant.link,
                dense: true,
                onPressed: _commitEditing,
                child: const Text('完成'),
              ),
            ],
          ),
        ],
      );
    }

    final done = widget.card.done && widget.card.kind == CardKind.todo;
    final contentColor = done
        ? AppPalette.muted.withValues(alpha: 0.68)
        : AppPalette.ink;
    return FluentInteractive(
      key: ValueKey('card-text-${widget.card.id}'),
      onTap: null,
      onDoubleTap: widget.interactive ? _startEditing : null,
      semanticLabel: widget.interactive ? '编辑：${widget.card.text}' : null,
      semanticButton: widget.interactive,
      cursor: SystemMouseCursors.basic,
      ringRadius: 2,
      builder: (context, state) {
        final previewMaxLines = widget.previewMaxLines;
        return Text(
          widget.card.text,
          maxLines: previewMaxLines,
          overflow: previewMaxLines == null
              ? TextOverflow.visible
              : TextOverflow.ellipsis,
          style: FluentType.cardText.copyWith(
            color: contentColor,
            decoration: done ? TextDecoration.lineThrough : TextDecoration.none,
            decorationColor: AppPalette.muted,
          ),
        );
      },
    );
  }
}

class _CardContextMenu extends StatelessWidget {
  const _CardContextMenu({
    required this.width,
    required this.cardId,
    required this.canToggleKind,
    required this.canFitToText,
    required this.canDelete,
    required this.isTodo,
    required this.onToggleKind,
    required this.onFitToText,
    required this.onDelete,
  });

  final double width;
  final String cardId;
  final bool canToggleKind;
  final bool canFitToText;
  final bool canDelete;
  final bool isTodo;
  final VoidCallback onToggleKind;
  final VoidCallback onFitToText;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final items = <Widget>[
      if (canToggleKind)
        FluentMenuItem(
          key: ValueKey('card-toggle-$cardId'),
          onPressed: onToggleKind,
          child: Row(
            children: [
              Icon(
                isTodo
                    ? CupertinoIcons.square_fill
                    : CupertinoIcons.check_mark_circled,
              ),
              const SizedBox(width: 10),
              Expanded(child: Text(isTodo ? '转为普通卡片' : '转为待办卡片')),
            ],
          ),
        ),
      if (canFitToText)
        FluentMenuItem(
          key: ValueKey('card-fit-$cardId'),
          onPressed: onFitToText,
          child: const Row(
            children: [
              Icon(CupertinoIcons.textformat),
              SizedBox(width: 10),
              Expanded(child: Text('大小适配文字')),
            ],
          ),
        ),
      if (canDelete)
        FluentMenuItem(
          key: ValueKey('card-delete-$cardId'),
          danger: true,
          onPressed: onDelete,
          child: const Row(
            children: [
              Icon(CupertinoIcons.delete),
              SizedBox(width: 10),
              Expanded(child: Text('删除')),
            ],
          ),
        ),
    ];
    final children = <Widget>[];
    for (var index = 0; index < items.length; index++) {
      if (index > 0) {
        children.add(const FluentMenuDivider());
      }
      children.add(items[index]);
    }
    return FluentFlyout(
      width: width,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}
