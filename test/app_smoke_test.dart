import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flics_thing/app.dart';
import 'package:flics_thing/data/card_repository.dart';
import 'package:flics_thing/state/board_controller.dart';
import 'package:flics_thing/state/sync_controller.dart';

import 'support/fakes.dart';

void main() {
  testWidgets('启动后显示应用名、空板子与待整理区', (tester) async {
    final temporary = Directory.systemTemp.createTempSync('flics_app_smoke_');
    final repository = CardRepository.open(
      '${temporary.path}${Platform.pathSeparator}board-data',
    );
    final board = BoardController(repository: repository);
    await board.load();
    final configStore = MemorySyncConfigStore();
    final secretStore = MemorySecretStore();
    final sync = SyncController(
      repository: repository,
      boardController: board,
      configStore: configStore,
      secretStore: secretStore,
      engine: ScriptedSyncEngine(onSync: (_, __) async => successfulSync()),
    );

    await tester.pumpWidget(
      FlicsThingApp(
        boardController: board,
        syncController: sync,
        configStore: configStore,
        secretStore: secretStore,
      ),
    );
    await tester.pump();

    final app = tester.widget<CupertinoApp>(find.byType(CupertinoApp));
    expect(app.title, "Note and Note");
    expect(find.text("Note and Note"), findsOneWidget);
    expect(find.text('待整理'), findsOneWidget);
    expect(find.text('记一下'), findsOneWidget);
    expect(find.text('双击空白处，直接写一张卡片'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    if (temporary.existsSync()) {
      temporary.deleteSync(recursive: true);
    }
  });
}
