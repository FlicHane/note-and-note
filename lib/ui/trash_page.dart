import 'package:flutter/cupertino.dart';

import '../state/board_controller.dart';
import '../state/sync_controller.dart';
import 'fluent/fluent_button.dart';
import 'fluent/fluent_dialog.dart';
import 'fluent/fluent_surface.dart';
import 'fluent/fluent_tokens.dart';

class TrashPage extends StatelessWidget {
  const TrashPage({
    super.key,
    required this.boardController,
    required this.syncController,
  });

  final BoardController boardController;
  final SyncController syncController;

  Future<void> _confirmEmpty(BuildContext context) async {
    final confirmed = await showCupertinoDialog<bool>(
      context: context,
      builder: (dialogContext) => FluentDialog(
        title: '清空回收站？',
        content: const Text('清空后，这些卡片无法在应用内恢复。'),
        actions: [
          FluentButton(
            key: const ValueKey('trash-empty-cancel'),
            dense: true,
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FluentButton(
            key: const ValueKey('trash-empty-confirm'),
            variant: FluentButtonVariant.dangerFilled,
            dense: true,
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('清空'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await boardController.emptyTrash();
      syncController.onLocalChange();
    }
  }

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
        middle: const Text('回收站', style: FluentType.subheading),
        trailing: ListenableBuilder(
          listenable: boardController,
          builder: (context, _) {
            final hasTrash = boardController.trashedCards.isNotEmpty;
            return FluentButton(
              key: const ValueKey('trash-empty-button'),
              variant: FluentButtonVariant.danger,
              dense: true,
              onPressed: hasTrash ? () => _confirmEmpty(context) : null,
              child: const Text('清空'),
            );
          },
        ),
      ),
      child: SafeArea(
        child: ListenableBuilder(
          listenable: boardController,
          builder: (context, _) {
            final cards = boardController.trashedCards;
            if (cards.isEmpty) {
              return Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      CupertinoIcons.trash,
                      size: 32,
                      color: FluentColors.textDisabled,
                    ),
                    const SizedBox(height: FluentSpacing.md),
                    Text(
                      '回收站是空的',
                      style: FluentType.body.copyWith(
                        color: FluentColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              );
            }
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: FluentLayout.pageMaxWidth,
                ),
                child: ListView.separated(
                  padding: const EdgeInsets.all(FluentLayout.pagePadding),
                  itemCount: cards.length,
                  separatorBuilder: (_, __) =>
                      const SizedBox(height: FluentSpacing.md),
                  itemBuilder: (context, index) {
                    final card = cards[index];
                    return FluentSurface(
                      level: FluentSurfaceLevel.solid,
                      padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  card.text.isEmpty ? '（空白卡片）' : card.text,
                                  maxLines: 4,
                                  overflow: TextOverflow.ellipsis,
                                  style: FluentType.body.copyWith(
                                    color: FluentColors.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: FluentSpacing.xs),
                                Text(
                                  card.placement.name == 'board'
                                      ? '原位置：板子'
                                      : '原位置：待整理区',
                                  style: FluentType.caption.copyWith(
                                    color: FluentColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: FluentSpacing.md),
                          FluentButton(
                            key: ValueKey('trash-restore-${card.id}'),
                            dense: true,
                            onPressed: () async {
                              await boardController.restoreCard(card.id);
                              syncController.onLocalChange();
                            },
                            child: const Text('恢复'),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
