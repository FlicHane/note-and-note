import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flics_thing/data/card_repository.dart';
import 'package:flics_thing/data/sync_config_store.dart';
import 'package:flics_thing/data/sync_types.dart';
import 'package:flics_thing/state/board_controller.dart';
import 'package:flics_thing/state/sync_controller.dart';
import 'package:flics_thing/ui/sync_status.dart';

import '../support/fakes.dart';

void main() {
  testWidgets('显示成功时间和同步按钮', (tester) async {
    final temporary = Directory.systemTemp.createTempSync('flics_status_ui_');
    final repository = CardRepository.open(
      '${temporary.path}${Platform.pathSeparator}board-data',
    );
    final board = BoardController(repository: repository);
    await board.load();
    final configStore = MemorySyncConfigStore(
      const SyncConfig(
        repoUrl: 'https://gitee.com/example/board.git',
        username: 'example',
      ),
    );
    final engine = ScriptedSyncEngine(
      onSync: (_, __) async => successfulSync(),
    );
    final sync = SyncController(
      repository: repository,
      boardController: board,
      configStore: configStore,
      secretStore: MemorySecretStore('token'),
      engine: engine,
    );

    await tester.pumpWidget(testApp(SyncStatus(controller: sync)));
    expect(find.text('尚未同步'), findsOneWidget);

    await sync.initialize();
    await tester.pump();
    expect(find.textContaining('已同步 '), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('sync-now-button')));
    await tester.pump();
    expect(engine.syncCalls, 2);

    await tester.pumpWidget(const SizedBox.shrink());
    sync.dispose();
    board.dispose();
    if (temporary.existsSync()) {
      temporary.deleteSync(recursive: true);
    }
  });

  testWidgets('冲突状态禁用立即同步按钮', (tester) async {
    final temporary = Directory.systemTemp.createTempSync(
      'flics_status_conflict_',
    );
    final repository = CardRepository.open(
      '${temporary.path}${Platform.pathSeparator}board-data',
    );
    final board = BoardController(repository: repository);
    await board.load();
    final configStore = MemorySyncConfigStore(
      const SyncConfig(
        repoUrl: 'https://gitee.com/example/board.git',
        username: 'example',
      ),
    );
    final engine = ScriptedSyncEngine(
      onSync: (_, __) async => SyncResult(
        outcome: SyncOutcome.conflict,
        completedAt: DateTime.utc(2026, 12, 31),
        conflicts: const [
          CardConflict(
            cardId: 'one',
            relativePath: 'board/cards/one.card',
            localText: 'local',
            remoteText: 'remote',
            markedText: '',
          ),
        ],
      ),
    );
    final sync = SyncController(
      repository: repository,
      boardController: board,
      configStore: configStore,
      secretStore: MemorySecretStore('token'),
      engine: engine,
    );
    await sync.initialize();

    await tester.pumpWidget(testApp(SyncStatus(controller: sync)));
    await tester.pump();
    expect(find.text('有卡片需要处理冲突'), findsOneWidget);
    final button = tester.widget<CupertinoButton>(
      find.byKey(const ValueKey('sync-now-button')),
    );
    expect(button.onPressed, isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    sync.dispose();
    board.dispose();
    if (temporary.existsSync()) {
      temporary.deleteSync(recursive: true);
    }
  });
}
