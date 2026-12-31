import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flics_thing/app.dart';
import 'package:flics_thing/data/card_repository.dart';
import 'package:flics_thing/data/sync_config_store.dart';
import 'package:flics_thing/data/sync_types.dart';
import 'package:flics_thing/domain/card.dart';
import 'package:flics_thing/domain/card_codec.dart';
import 'package:flics_thing/state/board_controller.dart';
import 'package:flics_thing/state/sync_controller.dart';
import 'package:flics_thing/ui/app_palette.dart';

import '../support/fakes.dart';

class _Harness {
  _Harness() {
    temporary = Directory.systemTemp.createTempSync('flics_board_ui_');
    repository = CardRepository.open(
      '${temporary.path}${Platform.pathSeparator}board-data',
    );
    board = BoardController(repository: repository);
    configStore = MemorySyncConfigStore();
    secretStore = MemorySecretStore('token');
    engine = ScriptedSyncEngine(onSync: (_, __) async => successfulSync());
    sync = SyncController(
      repository: repository,
      boardController: board,
      configStore: configStore,
      secretStore: secretStore,
      engine: engine,
    );
  }

  late final Directory temporary;
  late final CardRepository repository;
  late final BoardController board;
  late final MemorySyncConfigStore configStore;
  late final MemorySecretStore secretStore;
  late final ScriptedSyncEngine engine;
  late final SyncController sync;

  Future<void> start(WidgetTester tester) async {
    await tester.pumpWidget(
      FlicsThingApp(
        boardController: board,
        syncController: sync,
        configStore: configStore,
        secretStore: secretStore,
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  Future<void> settleIo(WidgetTester tester) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
  }

  Future<void> dispose(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    if (temporary.existsSync()) {
      temporary.deleteSync(recursive: true);
    }
  }
}

Future<void> _doubleTapAt(WidgetTester tester, Offset position) async {
  await tester.tapAt(position);
  await tester.pump(const Duration(milliseconds: 80));
  await tester.tapAt(position);
  await tester.pump();
  await tester.pump();
}

void main() {
  testWidgets('记一下后进入待整理区并写入仓库', (tester) async {
    final harness = _Harness();
    await harness.start(tester);

    await tester.tap(find.byKey(const ValueKey('quick-capture-button')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('quick-capture-field')),
      '买牛奶',
    );
    await tester.tap(find.byKey(const ValueKey('quick-capture-save')));
    await tester.pumpAndSettle();
    await harness.settleIo(tester);

    expect(find.text('买牛奶'), findsOneWidget);
    expect(harness.board.trayCards.single.text, '买牛奶');
    expect(harness.repository.loadAll().single.text, '买牛奶');

    await harness.dispose(tester);
  });

  testWidgets('从待整理区拖到板子，卡片落在指针位置', (tester) async {
    final harness = _Harness();
    late final Card card;
    await tester.runAsync(() async {
      card = await harness.board.createCard(
        text: '周末去爬山',
        placement: CardPlacement.tray,
      );
    });
    await harness.start(tester);

    final handle = find.byKey(ValueKey('tray-drag-${card.id}'));
    expect(handle, findsOneWidget);
    final gesture = await tester.startGesture(tester.getCenter(handle));
    await tester.pump();
    await gesture.moveBy(const Offset(-30, 0));
    await tester.pump();
    await gesture.moveTo(const Offset(180, 260));
    await tester.pump();
    await gesture.up();
    await tester.pump();
    await harness.settleIo(tester);

    expect(harness.board.trayCards, isEmpty);
    final placed = harness.board.boardCards.single;
    expect(placed.placement, CardPlacement.board);
    expect(placed.x, closeTo(180, 0.01));
    expect(placed.y, closeTo(196, 0.01));
    expect(harness.repository.loadAll().single.placement, CardPlacement.board);

    await harness.dispose(tester);
  });

  testWidgets('双击空白就地新建，双击卡片只编辑，空草稿不留文件', (tester) async {
    final harness = _Harness();
    await harness.start(tester);

    await _doubleTapAt(tester, const Offset(220, 280));
    final draft = harness.board.boardCards.single;
    expect(harness.board.isDraft(draft.id), isTrue);
    expect(draft.x, closeTo(220, 0.01));
    expect(draft.y, closeTo(216, 0.01));
    expect(find.byKey(ValueKey('card-editor-${draft.id}')), findsOneWidget);

    await tester.enterText(
      find.byKey(ValueKey('card-editor-${draft.id}')),
      '周末去爬山',
    );
    await tester.tap(find.byKey(ValueKey('card-finish-${draft.id}')));
    await tester.pump();
    // ignore: avoid_print
    print(
      'DEBUG after finish draft=${harness.board.isDraft(draft.id)} '
      'editor=${find.byKey(ValueKey('card-editor-${draft.id}')).evaluate().length}',
    );
    await harness.settleIo(tester);
    expect(harness.board.isDraft(draft.id), isFalse);
    expect(harness.repository.loadAll().single.text, '周末去爬山');

    final cardCenter = tester.getCenter(
      find.byKey(ValueKey('card-shell-${draft.id}')),
    );
    await _doubleTapAt(tester, cardCenter);
    expect(harness.board.boardCards, hasLength(1));
    expect(find.byKey(ValueKey('card-editor-${draft.id}')), findsOneWidget);
    await tester.tap(find.byKey(ValueKey('card-finish-${draft.id}')));
    await tester.pump();
    await harness.settleIo(tester);

    await _doubleTapAt(tester, const Offset(120, 450));
    expect(harness.board.boardCards, hasLength(2));
    final emptyDraft = harness.board.boardCards.firstWhere(
      (item) => harness.board.isDraft(item.id),
    );
    await tester.tapAt(const Offset(450, 520));
    await tester.pump();
    await harness.settleIo(tester);

    expect(harness.board.boardCards, hasLength(1));
    expect(harness.board.byId(emptyDraft.id), isNull);
    expect(
      File(harness.repository.pathFor(emptyDraft.id)).existsSync(),
      isFalse,
    );
    expect(harness.repository.loadAll(), hasLength(1));

    await harness.dispose(tester);
  });

  testWidgets('拖动板子上的卡片后保存新坐标', (tester) async {
    final harness = _Harness();
    late final Card card;
    await tester.runAsync(() async {
      card = await harness.board.createCard(
        text: '买牛奶',
        placement: CardPlacement.board,
        x: 70,
        y: 70,
      );
    });
    await harness.start(tester);

    await tester.drag(find.text('买牛奶'), const Offset(80, 50));
    await tester.pump();
    await harness.settleIo(tester);

    final moved = harness.board.byId(card.id)!;
    expect(moved.x, closeTo(150, 0.01));
    expect(moved.y, closeTo(120, 0.01));
    expect(harness.repository.loadAll().single.x, closeTo(150, 0.01));

    await harness.dispose(tester);
  });

  testWidgets('平移与滚轮缩放后，双击位置按板子坐标落盘', (tester) async {
    final harness = _Harness();
    await harness.start(tester);

    await tester.dragFrom(const Offset(300, 300), const Offset(100, 50));
    await tester.pump();

    final pointer = TestPointer(7, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(pointer.hover(const Offset(250, 300)));
    await tester.sendEventToBinding(pointer.scroll(const Offset(0, -180)));
    await tester.pump();

    final scale = math.exp(180 * 0.0015);
    final expectedX = 150 + (350 - 250) / scale;
    final expectedY = 186 + (400 - 64 - 236) / scale;
    await _doubleTapAt(tester, const Offset(350, 400));
    final draft = harness.board.boardCards.single;
    expect(draft.x, closeTo(expectedX, 0.05));
    expect(draft.y, closeTo(expectedY, 0.05));

    await tester.enterText(
      find.byKey(ValueKey('card-editor-${draft.id}')),
      '缩放后新建',
    );
    await tester.tap(find.byKey(ValueKey('card-finish-${draft.id}')));
    await tester.pump();
    await harness.settleIo(tester);

    await harness.dispose(tester);
  });

  testWidgets('搜索板子卡片后居中显示并短暂高亮', (tester) async {
    final harness = _Harness();
    late final Card target;
    await tester.runAsync(() async {
      target = await harness.board.createCard(
        text: '牛奶在很远的板子上',
        placement: CardPlacement.board,
        x: 900,
        y: 700,
      );
      await harness.board.createCard(
        text: '牛奶还在待整理区',
        placement: CardPlacement.tray,
      );
    });
    await harness.start(tester);

    await tester.tap(find.byKey(const ValueKey('board-search-button')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('search-field')), '牛奶');
    await tester.pump();
    expect(find.text('牛奶在很远的板子上'), findsOneWidget);
    expect(find.text('牛奶还在待整理区'), findsNothing);

    await tester.tap(find.byKey(ValueKey('search-result-${target.id}')));
    await tester.pumpAndSettle();
    final center = tester.getCenter(
      find.byKey(ValueKey('card-shell-${target.id}')),
    );
    expect(center.dx, closeTo(256, 1));
    expect(center.dy, inInclusiveRange(64, 600));

    BoxBorder? borderOf() {
      final shell = tester.widget<AnimatedContainer>(
        find.byKey(ValueKey('card-shell-${target.id}')),
      );
      final decoration = shell.decoration as BoxDecoration?;
      return decoration?.border;
    }

    expect((borderOf()! as Border).top.color, AppPalette.accent);
    await tester.pump(const Duration(milliseconds: 1900));
    await tester.pump(const Duration(milliseconds: 220));
    expect((borderOf()! as Border).top.color, AppPalette.line);

    await harness.dispose(tester);
  });

  testWidgets('待整理卡片的勾选与删除接到状态层', (tester) async {
    final harness = _Harness();
    late final Card card;
    await tester.runAsync(() async {
      card = await harness.board.createCard(
        text: '买牛奶',
        placement: CardPlacement.tray,
      );
    });
    await harness.start(tester);

    await tester.tap(find.byKey(ValueKey('card-check-${card.id}')));
    await tester.pump();
    await harness.settleIo(tester);
    expect(harness.board.byId(card.id)!.done, isTrue);
    expect(harness.repository.loadAll().single.done, isTrue);

    await tester.tap(find.byKey(ValueKey('card-delete-${card.id}')));
    await tester.pump();
    await harness.settleIo(tester);
    expect(harness.board.trayCards, isEmpty);
    expect(harness.board.trashedCards.single.id, card.id);
    expect(harness.repository.loadAll().single.isDeleted, isTrue);

    await harness.dispose(tester);
  });

  testWidgets('同步冲突自动弹窗，保留本机后继续同步', (tester) async {
    final harness = _Harness();
    harness.configStore.config = const SyncConfig(
      repoUrl: 'https://gitee.com/example/board.git',
      username: 'example',
    );
    late final Card card;
    await tester.runAsync(() async {
      card = await harness.board.createCard(
        text: '本机版本',
        placement: CardPlacement.board,
        x: 40,
        y: 50,
      );
    });
    final conflict = CardConflict(
      cardId: card.id,
      relativePath: harness.repository.relativePathFor(card.id),
      localText: CardCodec.encodeText(card),
      remoteText: CardCodec.encodeText(card.copyWith(text: '对方版本')),
      markedText: '<<<<<<< HEAD\n本机版本\n=======\n对方版本\n>>>>>>> origin/main',
    );
    harness.engine.onSync = (_, __) async {
      if (harness.engine.syncCalls == 1) {
        return SyncResult(
          outcome: SyncOutcome.conflict,
          completedAt: DateTime.utc(2026, 12, 31),
          conflicts: [conflict],
        );
      }
      return successfulSync();
    };
    await harness.sync.initialize();
    await harness.start(tester);
    await tester.pumpAndSettle();

    expect(find.text('发现同步冲突'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('conflict-keep-local')));
    await tester.pumpAndSettle();
    await harness.settleIo(tester);

    expect(find.text('发现同步冲突'), findsNothing);
    expect(harness.sync.phase, SyncPhase.success);
    expect(harness.engine.resolvedFiles, {
      conflict.relativePath: conflict.localText,
    });

    await harness.dispose(tester);
  });
}
