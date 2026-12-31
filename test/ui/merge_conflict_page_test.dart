import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flics_thing/data/sync_types.dart';
import 'package:flics_thing/domain/card.dart';
import 'package:flics_thing/domain/card_codec.dart';
import 'package:flics_thing/domain/conflict_chunks.dart';
import 'package:flics_thing/ui/merge_conflict_page.dart';

import '../support/fakes.dart';

class _MergeHost extends StatefulWidget {
  const _MergeHost(this.conflict);

  final CardConflict conflict;

  @override
  State<_MergeHost> createState() => _MergeHostState();
}

class _MergeHostState extends State<_MergeHost> {
  String? merged;

  Future<void> _open() async {
    final result = await Navigator.of(context).push<String>(
      CupertinoPageRoute(
        builder: (_) => MergeConflictPage(conflict: widget.conflict),
      ),
    );
    if (mounted) {
      setState(() => merged = result);
    }
  }

  @override
  Widget build(BuildContext context) {
    return CupertinoPageScaffold(
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CupertinoButton(
              key: const ValueKey('open-merge'),
              onPressed: _open,
              child: const Text('打开合并'),
            ),
            if (merged != null) const Text('merged', key: ValueKey('merged')),
          ],
        ),
      ),
    );
  }
}

CardConflict _conflictWithTwoChunks() {
  final base = CardCodec.encodeText(
    sampleCard(
      id: 'same',
      text: '占位',
      done: true,
      placement: CardPlacement.board,
      x: 36,
      y: 72,
    ),
  );
  final separator = base.indexOf('\n---\n');
  final header = base.substring(0, separator + 5);
  final marked =
      '$header'
      '固定开头\n'
      '<<<<<<< HEAD\n'
      'ours-one\n'
      '=======\n'
      'theirs-one\n'
      '>>>>>>> origin/main\n'
      '中间固定\n'
      '<<<<<<< HEAD\n'
      'ours-two\n'
      '=======\n'
      'theirs-two\n'
      '>>>>>>> origin/main\n'
      '固定结尾';
  return CardConflict(
    cardId: 'same',
    relativePath: 'board/cards/same.card',
    localText: base,
    remoteText: base,
    markedText: marked,
  );
}

String _finalText(WidgetTester tester) {
  return tester
      .widget<CupertinoTextField>(
        find.byKey(const ValueKey('merge-final-text')),
      )
      .controller!
      .text;
}

void main() {
  testWidgets('逐段选择后生成可解析卡片，并保留头部元数据', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1100, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(testApp(_MergeHost(_conflictWithTwoChunks())));
    await tester.tap(find.byKey(const ValueKey('open-merge')));
    await tester.pumpAndSettle();
    expect(find.text('冲突片段 1'), findsOneWidget);
    expect(find.text('冲突片段 2'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('merge-use-theirs-0')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('merge-use-ours-1')));
    await tester.pump();

    final composed = _finalText(tester);
    expect(composed, contains('theirs-one'));
    expect(composed, contains('ours-two'));
    expect(composed, isNot(contains('ours-one')));
    expect(composed, isNot(contains('theirs-two')));
    final decoded = CardCodec.decodeText(composed);
    expect(decoded.id, 'same');
    expect(decoded.done, isTrue);
    expect(decoded.placement, CardPlacement.board);
    expect(decoded.x, 36);
    expect(decoded.y, 72);

    await tester.tap(find.byKey(const ValueKey('merge-confirm')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('merged')), findsOneWidget);
  });

  testWidgets('手动修改生效，无效卡片格式会阻止确认', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1100, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(testApp(_MergeHost(_conflictWithTwoChunks())));
    await tester.tap(find.byKey(const ValueKey('open-merge')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('merge-final-text')),
      '这不是卡片文件',
    );
    await tester.tap(find.byKey(const ValueKey('merge-confirm')));
    await tester.pump();
    expect(find.byKey(const ValueKey('merge-error')), findsOneWidget);
    expect(find.byKey(const ValueKey('merged')), findsNothing);

    final original = _conflictWithTwoChunks();
    final parts = ConflictChunks.parse(original.markedText);
    final valid = ConflictChunks.compose(parts, [false, true]);
    await tester.enterText(
      find.byKey(const ValueKey('merge-final-text')),
      valid.replaceFirst('theirs-one', '手动合并结果'),
    );
    await tester.tap(find.byKey(const ValueKey('merge-confirm')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('merged')), findsOneWidget);
  });
}
