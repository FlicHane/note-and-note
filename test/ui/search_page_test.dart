import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flics_thing/data/card_repository.dart';
import 'package:flics_thing/domain/card.dart';
import 'package:flics_thing/state/board_controller.dart';
import 'package:flics_thing/ui/search_page.dart';

import '../support/fakes.dart';

class _SearchHost extends StatefulWidget {
  const _SearchHost(this.boardController);

  final BoardController boardController;

  @override
  State<_SearchHost> createState() => _SearchHostState();
}

class _SearchHostState extends State<_SearchHost> {
  String? selected;

  Future<void> _open() async {
    final result = await Navigator.of(context).push<String>(
      CupertinoPageRoute(
        builder: (_) => SearchPage(boardController: widget.boardController),
      ),
    );
    if (mounted) {
      setState(() => selected = result);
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
              key: const ValueKey('open-search'),
              onPressed: _open,
              child: const Text('打开搜索'),
            ),
            if (selected != null) Text('selected:$selected'),
          ],
        ),
      ),
    );
  }
}

void main() {
  testWidgets('只显示板子上未删除的匹配卡片并返回选中 id', (tester) async {
    final temporary = Directory.systemTemp.createTempSync('flics_search_ui_');
    final repository = CardRepository.open(
      '${temporary.path}${Platform.pathSeparator}board-data',
    );
    final board = BoardController(repository: repository);
    late final Card onBoard;
    await tester.runAsync(() async {
      await board.load();
      onBoard = await board.createCard(
        text: '牛奶在板子上',
        placement: CardPlacement.board,
      );
      await board.createCard(text: '牛奶在待整理区', placement: CardPlacement.tray);
      final deleted = await board.createCard(
        text: '牛奶已删除',
        placement: CardPlacement.board,
      );
      await board.deleteCard(deleted.id);
    });

    await tester.pumpWidget(testApp(_SearchHost(board)));
    await tester.tap(find.byKey(const ValueKey('open-search')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('search-field')), '牛奶');
    await tester.pump();

    expect(find.text('牛奶在板子上'), findsOneWidget);
    expect(find.text('牛奶在待整理区'), findsNothing);
    expect(find.text('牛奶已删除'), findsNothing);

    await tester.tap(find.byKey(ValueKey('search-result-${onBoard.id}')));
    await tester.pumpAndSettle();
    expect(find.text('selected:${onBoard.id}'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    board.dispose();
    if (temporary.existsSync()) {
      temporary.deleteSync(recursive: true);
    }
  });
}
