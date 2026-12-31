import 'package:flutter/cupertino.dart';

import '../domain/card.dart';
import '../state/board_controller.dart';
import 'card_widget.dart';
import 'fluent/fluent_button.dart';
import 'fluent/fluent_interaction.dart';
import 'fluent/fluent_tokens.dart';

class CardDragData {
  const CardDragData(this.card);

  final Card card;
}

const int _trayCardPreviewMaxLines = 2;

class TrayPanel extends StatelessWidget {
  const TrayPanel({
    super.key,
    required this.controller,
    required this.editingCardIds,
    required this.onQuickCapture,
    required this.onToggleDone,
    required this.onDelete,
    required this.onFitToText,
    required this.onSetKind,
    required this.onResize,
    required this.onCommitText,
    required this.onEditingChanged,
    required this.maxHeight,
  });

  final BoardController controller;
  final Set<String> editingCardIds;
  final VoidCallback onQuickCapture;
  final ValueChanged<String> onToggleDone;
  final ValueChanged<String> onDelete;
  final ValueChanged<String> onFitToText;
  final void Function(String id, CardKind kind) onSetKind;
  final void Function(String id, CardSizePatch patch) onResize;
  final void Function(String id, String text) onCommitText;
  final void Function(String id, bool editing) onEditingChanged;
  final double maxHeight;

  static const double _minCardWidth = 32;
  static const double _maxCardWidth = 148;
  static const double _panelPadding = 16;
  static const double _panelWidth = _maxCardWidth + _panelPadding * 2;

  @override
  Widget build(BuildContext context) {
    final cards = controller.trayCards;
    return SizedBox(
      width: _panelWidth,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.all(_panelPadding),
              child: FluentButton(
                key: const ValueKey('quick-capture-button'),
                variant: FluentButtonVariant.primary,
                expand: true,
                onPressed: onQuickCapture,
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(CupertinoIcons.add, size: 16),
                    SizedBox(width: 8),
                    Text('记一下'),
                  ],
                ),
              ),
            ),
            if (cards.isNotEmpty)
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(
                    _panelPadding,
                    0,
                    _panelPadding,
                    _panelPadding,
                  ),
                  itemCount: cards.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final card = cards[index];
                    final editing = editingCardIds.contains(card.id);
                    return Align(
                      alignment: Alignment.centerLeft,
                      child: _TrayCard(
                        card: card,
                        editing: editing,
                        onToggleDone: () => onToggleDone(card.id),
                        onDelete: () => onDelete(card.id),
                        onFitToText: () => onFitToText(card.id),
                        onSetKind: (kind) => onSetKind(card.id, kind),
                        onResize: (patch) => onResize(card.id, patch),
                        onCommitText: (text) => onCommitText(card.id, text),
                        onEditingChanged: (value) =>
                            onEditingChanged(card.id, value),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class MobileTrayDock extends StatefulWidget {
  const MobileTrayDock({
    super.key,
    required this.controller,
    required this.editingCardIds,
    required this.onQuickCapture,
    required this.onToggleDone,
    required this.onDelete,
    required this.onFitToText,
    required this.onSetKind,
    required this.onResize,
    required this.onCommitText,
    required this.onEditingChanged,
    required this.maxHeight,
  });

  final BoardController controller;
  final Set<String> editingCardIds;
  final VoidCallback onQuickCapture;
  final ValueChanged<String> onToggleDone;
  final ValueChanged<String> onDelete;
  final ValueChanged<String> onFitToText;
  final void Function(String id, CardKind kind) onSetKind;
  final void Function(String id, CardSizePatch patch) onResize;
  final void Function(String id, String text) onCommitText;
  final void Function(String id, bool editing) onEditingChanged;
  final double maxHeight;

  @override
  State<MobileTrayDock> createState() => _MobileTrayDockState();
}

class _MobileTrayDockState extends State<MobileTrayDock> {
  bool _open = false;

  void _setOpen(bool value) {
    if (_open != value) {
      setState(() => _open = value);
    }
  }

  @override
  Widget build(BuildContext context) {
    final motion = FluentMotion.of(context, FluentMotion.standard);
    return Stack(
      children: [
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: IgnorePointer(
            ignoring: !_open,
            child: AnimatedOpacity(
              opacity: _open ? 1 : 0,
              duration: motion,
              child: AnimatedSlide(
                offset: _open ? Offset.zero : const Offset(0, 1.05),
                duration: motion,
                curve: FluentMotion.curve,
                child: _MobileTrayCabinet(
                  controller: widget.controller,
                  editingCardIds: widget.editingCardIds,
                  onToggleDone: widget.onToggleDone,
                  onDelete: widget.onDelete,
                  onFitToText: widget.onFitToText,
                  onSetKind: widget.onSetKind,
                  onResize: widget.onResize,
                  onCommitText: widget.onCommitText,
                  onEditingChanged: widget.onEditingChanged,
                  maxHeight: widget.maxHeight,
                  onClose: () => _setOpen(false),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          right: 16,
          bottom: 16,
          child: IgnorePointer(
            ignoring: _open,
            child: AnimatedOpacity(
              opacity: _open ? 0 : 1,
              duration: motion,
              child: AnimatedScale(
                scale: _open ? 0.9 : 1,
                duration: motion,
                curve: FluentMotion.curve,
                child: _MobileQuickCaptureButton(
                  onTap: widget.onQuickCapture,
                  onLongPress: () => _setOpen(true),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _MobileQuickCaptureButton extends StatelessWidget {
  const _MobileQuickCaptureButton({
    required this.onTap,
    required this.onLongPress,
  });

  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final motion = FluentMotion.of(context, FluentMotion.fast);
    return GestureDetector(
      key: const ValueKey('mobile-quick-capture-button'),
      onLongPress: onLongPress,
      child: FluentInteractive(
        onTap: onTap,
        semanticLabel: '记一下，长按查看未放置的卡片',
        ringRadius: 16,
        builder: (context, state) {
          final color = state.pressed
              ? FluentColors.primaryPressed
              : state.hovered
              ? FluentColors.primaryHover
              : FluentColors.primary;
          return AnimatedContainer(
            duration: motion,
            curve: FluentMotion.curve,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(16),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x330078D4),
                  offset: Offset(0, 4),
                  blurRadius: 12,
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  CupertinoIcons.add,
                  size: 18,
                  color: FluentColors.white,
                ),
                const SizedBox(width: 8),
                Text(
                  '记一下',
                  style: FluentType.button.copyWith(
                    color: FluentColors.white,
                    fontSize: 15,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _MobileTrayCabinet extends StatelessWidget {
  const _MobileTrayCabinet({
    required this.controller,
    required this.editingCardIds,
    required this.onToggleDone,
    required this.onDelete,
    required this.onFitToText,
    required this.onSetKind,
    required this.onResize,
    required this.onCommitText,
    required this.onEditingChanged,
    required this.maxHeight,
    required this.onClose,
  });

  final BoardController controller;
  final Set<String> editingCardIds;
  final ValueChanged<String> onToggleDone;
  final ValueChanged<String> onDelete;
  final ValueChanged<String> onFitToText;
  final void Function(String id, CardKind kind) onSetKind;
  final void Function(String id, CardSizePatch patch) onResize;
  final void Function(String id, String text) onCommitText;
  final void Function(String id, bool editing) onEditingChanged;
  final double maxHeight;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final cards = controller.trayCards;
        return Container(
          constraints: BoxConstraints(maxHeight: maxHeight),
          clipBehavior: Clip.antiAlias,
          decoration: const BoxDecoration(
            color: FluentColors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
            boxShadow: [
              BoxShadow(
                color: Color(0x24000000),
                offset: Offset(0, -4),
                blurRadius: 20,
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 8),
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: FluentColors.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 8, 4),
                child: Row(
                  children: [
                    Text(
                      '未放置的卡片',
                      style: FluentType.subheading.copyWith(
                        color: FluentColors.textPrimary,
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (cards.isNotEmpty)
                      Text(
                        '${cards.length}',
                        style: FluentType.caption.copyWith(
                          color: FluentColors.textSecondary,
                        ),
                      ),
                    const Spacer(),
                    FluentIconButton(
                      icon: CupertinoIcons.xmark,
                      size: 32,
                      iconSize: 16,
                      semanticLabel: '收起未放置的卡片',
                      onPressed: onClose,
                    ),
                  ],
                ),
              ),
              if (cards.isEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                  child: Text(
                    '暂无未放置的卡片',
                    style: FluentType.body.copyWith(
                      color: FluentColors.textSecondary,
                    ),
                  ),
                )
              else
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (
                              var index = 0;
                              index < cards.length;
                              index++
                            ) ...[
                              if (index > 0) const SizedBox(height: 10),
                              _TrayCard(
                                card: cards[index],
                                width: constraints.maxWidth,
                                editing: editingCardIds.contains(
                                  cards[index].id,
                                ),
                                onToggleDone: () =>
                                    onToggleDone(cards[index].id),
                                onDelete: () => onDelete(cards[index].id),
                                onFitToText: () => onFitToText(cards[index].id),
                                onSetKind: (kind) =>
                                    onSetKind(cards[index].id, kind),
                                onResize: (patch) =>
                                    onResize(cards[index].id, patch),
                                onCommitText: (text) =>
                                    onCommitText(cards[index].id, text),
                                onEditingChanged: (value) =>
                                    onEditingChanged(cards[index].id, value),
                              ),
                            ],
                          ],
                        );
                      },
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _TrayCard extends StatelessWidget {
  const _TrayCard({
    required this.card,
    this.width,
    required this.editing,
    required this.onToggleDone,
    required this.onDelete,
    required this.onFitToText,
    required this.onSetKind,
    required this.onResize,
    required this.onCommitText,
    required this.onEditingChanged,
  });

  final Card card;
  final double? width;
  final bool editing;
  final VoidCallback onToggleDone;
  final VoidCallback onDelete;
  final VoidCallback onFitToText;
  final ValueChanged<CardKind> onSetKind;
  final ValueChanged<CardSizePatch> onResize;
  final ValueChanged<String> onCommitText;
  final ValueChanged<bool> onEditingChanged;

  @override
  Widget build(BuildContext context) {
    return CardWidget(
      key: ValueKey('tray-card-${card.id}'),
      card: card,
      previewMaxLines: _trayCardPreviewMaxLines,
      minWidth: width ?? TrayPanel._minCardWidth,
      maxWidth: width ?? TrayPanel._maxCardWidth,
      dragHandle: _TrayDragHandle(card: card, enabled: !editing),
      onToggleDone: onToggleDone,
      onDelete: onDelete,
      onFitToText: editing ? null : onFitToText,
      onSetKind: onSetKind,
      onResize: onResize,
      onCommitText: onCommitText,
      onEditingChanged: onEditingChanged,
    );
  }
}

class _TrayDragHandle extends StatelessWidget {
  const _TrayDragHandle({required this.card, required this.enabled});

  final Card card;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    const grip = _GripDots();
    if (!enabled) {
      return const Opacity(opacity: 0.3, child: grip);
    }
    return Draggable<CardDragData>(
      key: ValueKey('tray-drag-${card.id}'),
      data: CardDragData(card),
      rootOverlay: true,
      dragAnchorStrategy: pointerDragAnchorStrategy,
      feedback: CupertinoTheme(
        data: CupertinoTheme.of(context),
        child: Opacity(
          opacity: 0.92,
          child: CardWidget(
            card: card,
            previewMaxLines: _trayCardPreviewMaxLines,
            interactive: false,
            dragging: true,
          ),
        ),
      ),
      childWhenDragging: const Opacity(opacity: 0.25, child: grip),
      child: Semantics(
        label: '拖到板子上',
        child: const MouseRegion(cursor: SystemMouseCursors.grab, child: grip),
      ),
    );
  }
}

class _GripDots extends StatelessWidget {
  const _GripDots();

  @override
  Widget build(BuildContext context) {
    const dot = SizedBox(
      width: 3,
      height: 3,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: FluentColors.textSecondary,
          shape: BoxShape.circle,
        ),
      ),
    );
    return const SizedBox(
      width: 18,
      height: 32,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [dot, SizedBox(width: 4), dot],
          ),
          SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [dot, SizedBox(width: 4), dot],
          ),
          SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [dot, SizedBox(width: 4), dot],
          ),
        ],
      ),
    );
  }
}
