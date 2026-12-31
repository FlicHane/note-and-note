import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flics_thing/data/card_repository.dart';
import 'package:flics_thing/data/sync_config_store.dart';
import 'package:flics_thing/data/sync_types.dart';
import 'package:flics_thing/domain/card.dart';
import 'package:flics_thing/state/board_controller.dart';
import 'package:flics_thing/state/sync_controller.dart';

import '../support/fakes.dart';

void main() {
  late Directory temporary;
  late CardRepository repository;
  late BoardController boardController;
  late SyncConfigStore configStore;
  late MemorySecretStore secretStore;
  late ScriptedSyncEngine engine;

  SyncController buildController({
    Duration debounce = const Duration(milliseconds: 10),
    Duration retry = const Duration(milliseconds: 20),
  }) {
    return SyncController(
      repository: repository,
      boardController: boardController,
      configStore: configStore,
      secretStore: secretStore,
      engine: engine,
      debounceDuration: debounce,
      retryBaseDelay: retry,
      retryMaxDelay: const Duration(milliseconds: 80),
    );
  }

  setUp(() async {
    temporary = Directory.systemTemp.createTempSync('flics_sync_state_');
    repository = CardRepository.open(
      '${temporary.path}${Platform.pathSeparator}board-data',
    );
    boardController = BoardController(repository: repository);
    await boardController.load();
    configStore = SyncConfigStore(
      '${temporary.path}${Platform.pathSeparator}sync-config.json',
    );
    secretStore = MemorySecretStore('token-value');
    engine = ScriptedSyncEngine(onSync: (_, __) async => successfulSync());
  });

  tearDown(() {
    boardController.dispose();
    if (temporary.existsSync()) {
      temporary.deleteSync(recursive: true);
    }
  });

  Future<void> configure() async {
    await configStore.save(
      const SyncConfig(
        repoUrl: 'https://gitee.com/example/board.git',
        username: 'example',
      ),
    );
  }

  test('未配置同步仓库时初始化不访问网络', () async {
    final controller = buildController();
    await controller.initialize();

    expect(controller.phase, SyncPhase.unconfigured);
    expect(engine.syncCalls, 0);
    controller.dispose();
  });

  test('本地改动经过防抖后同步，失败会保留本地并自动重试', () async {
    await configure();
    final firstAttempt = Completer<void>();
    final retryAttempt = Completer<void>();
    engine.onSync = (_, __) async {
      if (engine.syncCalls == 1) {
        firstAttempt.complete();
        throw const SocketException('offline');
      }
      retryAttempt.complete();
      return successfulSync();
    };
    final controller = buildController();

    await boardController.createCard(
      text: '断网也能记',
      placement: CardPlacement.tray,
    );
    controller.onLocalChange();
    await firstAttempt.future.timeout(const Duration(seconds: 1));
    await Future<void>.delayed(const Duration(milliseconds: 5));
    expect(controller.phase, SyncPhase.failed);
    expect(controller.message, contains('网络'));
    expect(boardController.trayCards.single.text, '断网也能记');

    await retryAttempt.future.timeout(const Duration(seconds: 1));
    await Future<void>.delayed(const Duration(milliseconds: 5));
    expect(controller.phase, SyncPhase.success);
    expect(engine.syncCalls, 2);
    controller.dispose();
  });

  test('回到前台会主动拉取，立即同步会绕过防抖', () async {
    await configure();
    final controller = buildController(debounce: const Duration(hours: 1));
    await controller.initialize();
    expect(engine.syncCalls, 1);

    await controller.onAppResumed();
    expect(engine.syncCalls, 2);

    await controller.syncNow();
    expect(engine.syncCalls, 3);
    controller.dispose();
  });

  test('冲突时暂停同步，逐个保存选择后提交并继续', () async {
    await configure();
    final firstConflict = CardConflict(
      cardId: 'one',
      relativePath: 'board/cards/one.card',
      localText: 'flic-card 1\nid: one\n---\n本机一',
      remoteText: 'flic-card 1\nid: one\n---\n远端一',
      markedText: '<<<<<<< HEAD\n本机一\n=======\n远端一\n>>>>>>> origin/main',
    );
    final secondConflict = CardConflict(
      cardId: 'two',
      relativePath: 'board/cards/two.card',
      localText: 'flic-card 1\nid: two\n---\n本机二',
      remoteText: 'flic-card 1\nid: two\n---\n远端二',
      markedText: '<<<<<<< HEAD\n本机二\n=======\n远端二\n>>>>>>> origin/main',
    );
    engine.onSync = (_, __) async {
      if (engine.syncCalls == 1) {
        return SyncResult(
          outcome: SyncOutcome.conflict,
          completedAt: DateTime.utc(2026, 12, 31),
          conflicts: [firstConflict, secondConflict],
        );
      }
      return successfulSync();
    };
    final controller = buildController(
      debounce: const Duration(milliseconds: 5),
    );
    await controller.initialize();

    expect(controller.phase, SyncPhase.conflict);
    await controller.syncNow();
    expect(engine.syncCalls, 1);

    await boardController.createCard(
      text: '冲突期间仍保存在本机',
      placement: CardPlacement.tray,
    );
    controller.onLocalChange();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(engine.syncCalls, 1);
    expect(boardController.trayCards, hasLength(1));

    await controller.keepLocalConflict();
    expect(controller.activeConflict?.cardId, 'two');
    expect(engine.resolvedFiles, isNull);
    await controller.useRemoteConflict();

    expect(engine.resolvedFiles, {
      firstConflict.relativePath: firstConflict.localText,
      secondConflict.relativePath: secondConflict.remoteText,
    });
    expect(controller.phase, SyncPhase.success);
    expect(engine.syncCalls, 2);
    controller.dispose();
  });
}
