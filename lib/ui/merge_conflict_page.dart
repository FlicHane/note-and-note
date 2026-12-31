import 'package:flutter/cupertino.dart';

import '../data/sync_types.dart';
import '../domain/board.dart';
import '../domain/card_codec.dart';
import '../domain/conflict_chunks.dart';
import 'fluent/fluent_button.dart';
import 'fluent/fluent_input.dart';
import 'fluent/fluent_tokens.dart';

class MergeConflictPage extends StatefulWidget {
  const MergeConflictPage({super.key, required this.conflict});

  final CardConflict conflict;

  @override
  State<MergeConflictPage> createState() => _MergeConflictPageState();
}

class _MergeConflictPageState extends State<MergeConflictPage> {
  late final List<ConflictPart> _parts;
  late final List<bool> _chooseOurs;
  late final TextEditingController _finalController;
  String? _error;

  int get _conflictCount =>
      _parts.where((part) => part.kind == ConflictPartKind.conflict).length;

  @override
  void initState() {
    super.initState();
    _parts = ConflictChunks.parse(widget.conflict.markedText);
    _chooseOurs = List.filled(_conflictCount, true);
    _finalController = TextEditingController(
      text: ConflictChunks.compose(_parts, _chooseOurs),
    );
  }

  @override
  void dispose() {
    _finalController.dispose();
    super.dispose();
  }

  void _select(int conflictIndex, bool ours) {
    setState(() {
      _chooseOurs[conflictIndex] = ours;
      _finalController.text = ConflictChunks.compose(_parts, _chooseOurs);
      _error = null;
    });
  }

  void _confirm() {
    if (widget.conflict.relativePath.endsWith('.board')) {
      try {
        final board = BoardCodec.decodeText(_finalController.text);
        if (board.id != widget.conflict.cardId) {
          setState(() => _error = '合并结果必须保留原板子 id：${widget.conflict.cardId}');
          return;
        }
        Navigator.of(context).pop(_finalController.text);
      } on FormatException catch (error) {
        setState(() => _error = '合并结果不是有效的板子文件：${error.message}');
      }
      return;
    }
    try {
      final card = CardCodec.decodeText(_finalController.text);
      if (card.id != widget.conflict.cardId) {
        setState(() => _error = '合并结果必须保留原卡片 id：${widget.conflict.cardId}');
        return;
      }
      Navigator.of(context).pop(_finalController.text);
    } on FormatException catch (error) {
      setState(() => _error = '合并结果不是有效的卡片文件：${error.message}');
    }
  }

  @override
  Widget build(BuildContext context) {
    var conflictIndex = 0;
    final rows = <Widget>[];
    for (final part in _parts) {
      if (part.kind == ConflictPartKind.text) {
        if (part.text.trim().isNotEmpty) {
          rows.add(
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: FluentSpacing.md),
              padding: const EdgeInsets.all(FluentSpacing.md),
              decoration: BoxDecoration(
                color: FluentColors.subtleFill,
                borderRadius: BorderRadius.circular(FluentRadius.menuItem),
              ),
              child: Text(
                part.text,
                style: FluentType.body.copyWith(
                  fontSize: 13,
                  color: FluentColors.textSecondary,
                ),
              ),
            ),
          );
        }
        continue;
      }
      final index = conflictIndex;
      conflictIndex += 1;
      final oursSelected = _chooseOurs[index];
      rows.add(
        Container(
          margin: const EdgeInsets.only(bottom: FluentSpacing.lg),
          padding: const EdgeInsets.all(FluentSpacing.lg),
          decoration: FluentDecoration.solidCard(
            border: Border.all(
              color: FluentColors.primary.withValues(alpha: 0.55),
              width: 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '冲突片段 ${index + 1}',
                style: FluentType.body.copyWith(
                  fontWeight: FontWeight.w600,
                  color: FluentColors.textPrimary,
                ),
              ),
              const SizedBox(height: FluentSpacing.sm),
              Wrap(
                spacing: FluentSpacing.sm,
                runSpacing: FluentSpacing.sm,
                children: [
                  FluentButton(
                    key: ValueKey('merge-use-ours-$index'),
                    variant: oursSelected
                        ? FluentButtonVariant.primary
                        : FluentButtonVariant.standard,
                    dense: true,
                    onPressed: () => _select(index, true),
                    child: const Text('使用本机'),
                  ),
                  FluentButton(
                    key: ValueKey('merge-use-theirs-$index'),
                    variant: oursSelected
                        ? FluentButtonVariant.standard
                        : FluentButtonVariant.primary,
                    dense: true,
                    onPressed: () => _select(index, false),
                    child: const Text('使用对方'),
                  ),
                ],
              ),
              const SizedBox(height: FluentSpacing.md),
              _ConflictPreview(
                label: '本机',
                text: part.ours,
                highlighted: oursSelected,
              ),
              const SizedBox(height: FluentSpacing.sm),
              _ConflictPreview(
                label: '对方',
                text: part.theirs,
                highlighted: !oursSelected,
              ),
            ],
          ),
        ),
      );
    }

    return CupertinoPageScaffold(
      backgroundColor: FluentColors.page,
      navigationBar: CupertinoNavigationBar(
        backgroundColor: FluentColors.page,
        border: const Border(
          bottom: BorderSide(color: FluentColors.divider, width: 1),
        ),
        leading: const CupertinoNavigationBarBackButton(
          previousPageTitle: '冲突',
        ),
        middle: const Text('合并两份', style: FluentType.subheading),
      ),
      child: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 800),
                  child: ListView(
                    padding: const EdgeInsets.all(FluentLayout.pagePadding),
                    children: [
                      Text(
                        '逐个冲突片段选择本机或对方，也可以直接修改最下面的最终文本。确认后会检查卡片格式。',
                        style: FluentType.body.copyWith(
                          color: FluentColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: FluentSpacing.lg),
                      ...rows,
                      const SizedBox(height: FluentSpacing.sm),
                      Text(
                        '最终卡片文件',
                        style: FluentType.body.copyWith(
                          fontWeight: FontWeight.w600,
                          color: FluentColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: FluentSpacing.sm),
                      FluentInput(
                        fieldKey: const ValueKey('merge-final-text'),
                        controller: _finalController,
                        minLines: 12,
                        maxLines: null,
                        style: FluentType.mono.copyWith(
                          color: FluentColors.textPrimary,
                        ),
                        onChanged: (_) {
                          if (_error != null) {
                            setState(() => _error = null);
                          }
                        },
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: FluentSpacing.md),
                        Text(
                          _error!,
                          key: const ValueKey('merge-error'),
                          style: FluentType.caption.copyWith(
                            color: FluentColors.error,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
              decoration: const BoxDecoration(
                color: FluentColors.page,
                border: Border(
                  top: BorderSide(color: FluentColors.divider, width: 1),
                ),
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 800),
                  child: FluentButton(
                    key: const ValueKey('merge-confirm'),
                    variant: FluentButtonVariant.primary,
                    expand: true,
                    onPressed: _confirm,
                    child: const Text('确认合并结果'),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ConflictPreview extends StatelessWidget {
  const _ConflictPreview({
    required this.label,
    required this.text,
    required this.highlighted,
  });

  final String label;
  final String text;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final duration = FluentMotion.of(context, FluentMotion.fast);
    return AnimatedContainer(
      duration: duration,
      curve: FluentMotion.curve,
      padding: const EdgeInsets.all(FluentSpacing.md),
      decoration: BoxDecoration(
        color: highlighted ? FluentColors.primarySoft : FluentColors.subtleFill,
        borderRadius: BorderRadius.circular(FluentRadius.menuItem),
        border: Border.all(
          color: highlighted
              ? FluentColors.primary.withValues(alpha: 0.45)
              : FluentColors.transparent,
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: FluentType.label.copyWith(color: FluentColors.textSecondary),
          ),
          const SizedBox(height: FluentSpacing.xs),
          Text(
            text,
            style: FluentType.mono.copyWith(color: FluentColors.textPrimary),
          ),
        ],
      ),
    );
  }
}
