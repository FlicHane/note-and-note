import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flics_thing/data/card_repository.dart';
import 'package:flics_thing/data/sync_config_store.dart';
import 'package:flics_thing/domain/card.dart';
import 'package:flics_thing/state/board_controller.dart';
import 'package:flics_thing/state/sync_controller.dart';
import 'package:flics_thing/ui/trash_page.dart';

import '../support/fakes.dart';

class _TrashHost extends StatelessWidget {
  const _TrashHost({
    required this.boardController,
    required this.syncController,
  });

  final BoardController boardController;
  final SyncController syncController;

  @override
  Widget build(BuildContext context) {
    return CupertinoPageScaffold(
      child: Center(
        child: CupertinoButton(
          key: const ValueKey('open-trash'),
          onPressed: () {
            Navigator.of(context).push<void>(
              CupertinoPageRoute(
                builder: (_) => TrashPage(
                  boardController: boardController,
                  syncController: syncController,
                ),
              ),
            );
          },
          child: const Text('打开回收站'),
        ),
      ),
    );
  }
}

Future<void> _settleIo(WidgetTester tester) async {
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 40)),
  );
  await tester.pump();
}

void main() {
  testWidgets('恢复回到原位置，清空需要确认且取消不删除', (tester) async {
    final temporary = Directory.systemTemp.createTempSync('flics_trash_ui_');
    final repository = CardRepository.open(
      '${temporary.path}${Platform.pathSeparator}board-data',
    );
    final board = BoardController(repository: repository);
    await board.load();
    final sync = SyncController(
      repository: repository,
      boardController: board,
      configStore: SyncConfigStore(
        '${temporary.path}${Platform.pathSeparator}sync-config.json',
      ),
      secretStore: MemorySecretStore(),
      engine: ScriptedSyncEngine(onSync: (_, __) async => successfulSync()),
    );
    late final Card card;
    await tester.runAsync(() async {
      await board.load();
      card = await board.createCard(
        text: '周末去爬山',
        placement: CardPlacement.board,
        x: 25,
        y: 60,
      );
      await board.deleteCard(card.id);
    });

    await tester.pumpWidget(
      testApp(_TrashHost(boardController: board, syncController: sync)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('open-trash')));
    await tester.pumpAndSettle();
    expect(find.text('周末去爬山'), findsOneWidget);

    await tester.tap(find.byKey(ValueKey('trash-restore-${card.id}')));
    await tester.pump();
    await _settleIo(tester);
    await tester.pump();
    expect(board.boardCards.single.x, 25);
    expect(board.trashedCards, isEmpty);

    await tester.runAsync(() => board.deleteCard(card.id));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('trash-empty-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('trash-empty-cancel')));
    await tester.pumpAndSettle();
    expect(File(repository.pathFor(card.id)).existsSync(), isTrue);
    expect(board.trashedCards, hasLength(1));

    await tester.tap(find.byKey(const ValueKey('trash-empty-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('trash-empty-confirm')));
    await tester.pump();
    await _settleIo(tester);
    await tester.pump();
    expect(board.trashedCards, isEmpty);
    expect(File(repository.pathFor(card.id)).existsSync(), isFalse);

    await tester.pumpWidget(const SizedBox.shrink());
    sync.dispose();
    board.dispose();
    if (temporary.existsSync()) {
      temporary.deleteSync(recursive: true);
    }
  });
}
