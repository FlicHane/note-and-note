import 'package:flutter/cupertino.dart';

import '../domain/card.dart';
import '../state/board_controller.dart';
import 'fluent/fluent_input.dart';
import 'fluent/fluent_interaction.dart';
import 'fluent/fluent_tokens.dart';

class SearchPage extends StatefulWidget {
  const SearchPage({super.key, required this.boardController});

  final BoardController boardController;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final _controller = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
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
        middle: const Text('搜索板子', style: FluentType.subheading),
      ),
      child: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: FluentLayout.formMaxWidth,
            ),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
                  child: FluentInput(
                    fieldKey: const ValueKey('search-field'),
                    controller: _controller,
                    autofocus: true,
                    placeholder: '搜索板子上的卡片',
                    prefix: const Icon(CupertinoIcons.search),
                    onChanged: (value) => setState(() => _query = value),
                  ),
                ),
                Expanded(
                  child: ListenableBuilder(
                    listenable: widget.boardController,
                    builder: (context, _) {
                      if (_query.trim().isEmpty) {
                        return const _SearchHint(
                          icon: CupertinoIcons.search,
                          text: '输入文字，搜索已经摆到板子上的卡片',
                        );
                      }
                      final results = widget.boardController.searchBoard(
                        _query,
                      );
                      if (results.isEmpty) {
                        return const _SearchHint(
                          icon: CupertinoIcons.doc_text_search,
                          text: '没有找到匹配的卡片',
                        );
                      }
                      return ListView.separated(
                        padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
                        itemCount: results.length,
                        separatorBuilder: (_, __) =>
                            const SizedBox(height: FluentSpacing.sm),
                        itemBuilder: (context, index) {
                          final card = results[index];
                          return _SearchResultCard(
                            card: card,
                            onTap: () => Navigator.of(context).pop(card.id),
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SearchResultCard extends StatelessWidget {
  const _SearchResultCard({required this.card, required this.onTap});

  final Card card;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final duration = FluentMotion.of(context, FluentMotion.fast);
    final done = card.done;
    return FluentInteractive(
      key: ValueKey('search-result-${card.id}'),
      onTap: onTap,
      ringRadius: FluentRadius.card,
      semanticLabel: card.text,
      builder: (context, state) => AnimatedContainer(
        duration: duration,
        curve: FluentMotion.curve,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: FluentDecoration.solidCard(
          hovered: state.hovered,
          color: state.pressed ? FluentColors.subtleFill : FluentColors.white,
        ),
        child: Row(
          children: [
            Icon(
              done
                  ? CupertinoIcons.check_mark_circled_solid
                  : CupertinoIcons.circle,
              size: 18,
              color: done ? FluentColors.success : FluentColors.textSecondary,
            ),
            const SizedBox(width: FluentSpacing.md),
            Expanded(
              child: Text(
                card.text,
                maxLines: 4,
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
      ),
    );
  }
}

class _SearchHint extends StatelessWidget {
  const _SearchHint({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 32, color: FluentColors.textDisabled),
            const SizedBox(height: FluentSpacing.md),
            Text(
              text,
              textAlign: TextAlign.center,
              style: FluentType.body.copyWith(
                color: FluentColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
