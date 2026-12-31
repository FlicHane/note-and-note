import 'dart:math' as math;

import 'package:flutter/cupertino.dart';

import '../domain/card.dart';
import '../state/board_controller.dart';
import 'fluent/fluent_button.dart';
import 'fluent/fluent_flyout.dart';
import 'fluent/fluent_input.dart';
import 'fluent/fluent_tokens.dart';

class InlineSearch extends StatefulWidget {
  const InlineSearch({
    super.key,
    required this.controller,
    required this.onSelected,
    required this.onClose,
  });

  final BoardController controller;
  final ValueChanged<String> onSelected;
  final VoidCallback onClose;

  @override
  State<InlineSearch> createState() => _InlineSearchState();
}

class _InlineSearchState extends State<InlineSearch> {
  final _textController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final width = math.min(520.0, MediaQuery.sizeOf(context).width - 48);
    return SizedBox(
      width: width,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FluentFlyout(
            padding: const EdgeInsets.all(6),
            child: Row(
              children: [
                Expanded(
                  child: FluentInput(
                    fieldKey: const ValueKey('search-field'),
                    controller: _textController,
                    autofocus: true,
                    placeholder: '搜索板子上的卡片',
                    prefix: const Icon(CupertinoIcons.search),
                    onChanged: (value) => setState(() => _query = value),
                    onSubmitted: (_) {
                      final results = widget.controller.searchBoard(_query);
                      if (results.isNotEmpty) {
                        widget.onSelected(results.first.id);
                      }
                    },
                  ),
                ),
                const SizedBox(width: FluentSpacing.xs),
                FluentIconButton(
                  key: const ValueKey('search-close-button'),
                  icon: CupertinoIcons.xmark,
                  iconSize: 16,
                  semanticLabel: '关闭搜索',
                  onPressed: widget.onClose,
                ),
              ],
            ),
          ),
          if (_query.trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: FluentSpacing.sm),
              child: ListenableBuilder(
                listenable: widget.controller,
                builder: (context, _) {
                  final results = widget.controller.searchBoard(_query);
                  if (results.isEmpty) {
                    return FluentFlyout(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: FluentSpacing.lg,
                        vertical: FluentSpacing.lg,
                      ),
                      child: Text(
                        '没有找到匹配的卡片',
                        style: FluentType.body.copyWith(
                          color: FluentColors.textSecondary,
                        ),
                      ),
                    );
                  }
                  return FluentFlyout(
                    constraints: const BoxConstraints(maxHeight: 344),
                    child: ListView.separated(
                      shrinkWrap: true,
                      padding: EdgeInsets.zero,
                      itemCount: results.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 2),
                      itemBuilder: (context, index) {
                        final card = results[index];
                        return _SearchResultRow(
                          card: card,
                          onTap: () => widget.onSelected(card.id),
                        );
                      },
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _SearchResultRow extends StatelessWidget {
  const _SearchResultRow({required this.card, required this.onTap});

  final Card card;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isTodo = card.kind == CardKind.todo;
    final done = isTodo && card.done;
    final icon = isTodo
        ? card.done
              ? CupertinoIcons.check_mark_circled_solid
              : CupertinoIcons.circle
        : CupertinoIcons.doc_text;
    final iconColor = done
        ? FluentColors.success
        : FluentColors.textSecondary;
    return FluentMenuItem(
      key: ValueKey('search-result-${card.id}'),
      height: null,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      semanticLabel: card.text,
      onPressed: onTap,
      child: Row(
        children: [
          Icon(icon, size: 16, color: iconColor),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              card.text,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: FluentType.body.copyWith(
                color: done
                    ? FluentColors.textSecondary
                    : FluentColors.textPrimary,
                decoration: done
                    ? TextDecoration.lineThrough
                    : TextDecoration.none,
                decorationColor: FluentColors.textSecondary,
              ),
            ),
          ),
          const SizedBox(width: FluentSpacing.sm),
          const Icon(
            CupertinoIcons.chevron_right,
            size: 14,
            color: FluentColors.textDisabled,
          ),
        ],
      ),
    );
  }
}
