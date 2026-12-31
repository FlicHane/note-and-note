import 'dart:math' as math;

import 'package:flutter/cupertino.dart';

import '../domain/board.dart';
import '../state/board_controller.dart';
import 'fluent/fluent_button.dart';
import 'fluent/fluent_dialog.dart';
import 'fluent/fluent_flyout.dart';
import 'fluent/fluent_input.dart';
import 'fluent/fluent_tokens.dart';

Future<void> showBoardMenu(
  BuildContext context, {
  required Rect anchorRect,
  required BoardController controller,
  required Future<void> Function(String name) onCreateBoard,
  required Future<void> Function(String boardId, String name) onRenameBoard,
  VoidCallback? onEnterWidgetMode,
  VoidCallback? onOpenWidgetModeSettings,
}) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: '关闭板子菜单',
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
          ? overlay.globalToLocal(anchorRect.topLeft)
          : anchorRect.topLeft;
      const menuWidth = 220.0;
      const menuMaxHeight = 380.0;
      final left = local.dx
          .clamp(8.0, math.max(8.0, overlaySize.width - menuWidth - 8))
          .toDouble();
      final top = (local.dy + anchorRect.height + 4)
          .clamp(8.0, math.max(8.0, overlaySize.height - menuMaxHeight - 8))
          .toDouble();
      return Stack(
        children: [
          Positioned(
            left: left,
            top: top,
            child: _BoardMenu(
              width: menuWidth,
              maxHeight: menuMaxHeight,
              controller: controller,
              onCreateBoard: onCreateBoard,
              onRenameBoard: onRenameBoard,
              onEnterWidgetMode: onEnterWidgetMode,
              onOpenWidgetModeSettings: onOpenWidgetModeSettings,
              onClose: () => Navigator.of(dialogContext).pop(),
            ),
          ),
        ],
      );
    },
  );
}

class _BoardMenu extends StatelessWidget {
  const _BoardMenu({
    required this.width,
    required this.maxHeight,
    required this.controller,
    required this.onCreateBoard,
    required this.onRenameBoard,
    this.onEnterWidgetMode,
    this.onOpenWidgetModeSettings,
    required this.onClose,
  });

  final double width;
  final double maxHeight;
  final BoardController controller;
  final Future<void> Function(String name) onCreateBoard;
  final Future<void> Function(String boardId, String name) onRenameBoard;
  final VoidCallback? onEnterWidgetMode;
  final VoidCallback? onOpenWidgetModeSettings;
  final VoidCallback onClose;

  String _nextBoardName(List<Board> boards) {
    final names = boards.map((board) => board.name).toSet();
    var index = 1;
    while (names.contains('板子 $index')) {
      index += 1;
    }
    return '板子 $index';
  }

  @override
  Widget build(BuildContext context) {
    return FluentFlyout(
      width: width,
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final boards = controller.boards;
          final currentId = controller.currentBoardId;
          return SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final board in boards)
                  Row(
                    children: [
                      Expanded(
                        child: FluentMenuItem(
                          key: ValueKey('board-item-${board.id}'),
                          onPressed: () {
                            controller.selectBoard(board.id);
                            onClose();
                          },
                          child: Row(
                            children: [
                              Icon(
                                board.id == currentId
                                    ? CupertinoIcons.check_mark
                                    : CupertinoIcons.square,
                                size: 16,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  board.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      FluentIconButton(
                        key: ValueKey('board-rename-${board.id}'),
                        icon: CupertinoIcons.pencil,
                        size: 32,
                        iconSize: 16,
                        semanticLabel: '重命名 ${board.name}',
                        onPressed: () async {
                          final name = await showBoardNameDialog(
                            context,
                            title: '重命名板子',
                            initialValue: board.name,
                          );
                          if (name == null || name == board.name) {
                            return;
                          }
                          await onRenameBoard(board.id, name);
                        },
                      ),
                    ],
                  ),
                if (onEnterWidgetMode != null)
                  FluentMenuItem(
                    key: const ValueKey('board-widget-mode-item'),
                    onPressed: () {
                      onEnterWidgetMode!();
                      onClose();
                    },
                    child: const Row(
                      children: [
                        Icon(CupertinoIcons.sidebar_left, size: 16),
                        SizedBox(width: 8),
                        Expanded(child: Text('桌面组件模式')),
                      ],
                    ),
                  ),
                if (onOpenWidgetModeSettings != null)
                  FluentMenuItem(
                    key: const ValueKey('board-widget-settings-item'),
                    onPressed: () {
                      onOpenWidgetModeSettings!();
                      onClose();
                    },
                    child: const Row(
                      children: [
                        Icon(CupertinoIcons.gear, size: 16),
                        SizedBox(width: 8),
                        Expanded(child: Text('组件模式设置')),
                      ],
                    ),
                  ),
                const FluentMenuDivider(),
                FluentMenuItem(
                  key: const ValueKey('board-create-item'),
                  onPressed: () async {
                    final name = await showBoardNameDialog(
                      context,
                      title: '新建板子',
                      initialValue: _nextBoardName(boards),
                    );
                    if (name == null) {
                      return;
                    }
                    await onCreateBoard(name);
                    if (context.mounted) {
                      onClose();
                    }
                  },
                  child: const Row(
                    children: [
                      Icon(CupertinoIcons.add, size: 16),
                      SizedBox(width: 8),
                      Expanded(child: Text('新建板子')),
                    ],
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

Future<String?> showBoardNameDialog(
  BuildContext context, {
  required String title,
  String initialValue = '',
}) {
  return showCupertinoDialog<String>(
    context: context,
    builder: (dialogContext) =>
        _BoardNameDialog(title: title, initialValue: initialValue),
  );
}

class _BoardNameDialog extends StatefulWidget {
  const _BoardNameDialog({required this.title, required this.initialValue});

  final String title;
  final String initialValue;

  @override
  State<_BoardNameDialog> createState() => _BoardNameDialogState();
}

class _BoardNameDialogState extends State<_BoardNameDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue)
      ..selection = TextSelection.collapsed(offset: widget.initialValue.length);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _controller.text.trim();
    if (name.isEmpty) {
      return;
    }
    Navigator.of(
      context,
    ).pop(name.length > 40 ? name.substring(0, 40).trim() : name);
  }

  @override
  Widget build(BuildContext context) {
    return FluentDialog(
      title: widget.title,
      content: FluentInput(
        fieldKey: const ValueKey('board-name-field'),
        controller: _controller,
        autofocus: true,
        placeholder: '板子名称',
        showFocusRing: false,
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        FluentButton(
          key: const ValueKey('board-name-cancel'),
          dense: true,
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FluentButton(
          key: const ValueKey('board-name-save'),
          variant: FluentButtonVariant.primary,
          dense: true,
          onPressed: _submit,
          child: const Text('保存'),
        ),
      ],
    );
  }
}
