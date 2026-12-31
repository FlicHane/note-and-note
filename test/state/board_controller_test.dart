import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flics_thing/data/card_repository.dart';
import 'package:flics_thing/domain/card.dart';
import 'package:flics_thing/state/board_controller.dart';

void main() {
  late Directory temporary;
  late CardRepository repository;
  late BoardController controller;
  late int sequence;

  BoardController buildController() {
    return BoardController(
      repository: repository,
      idGenerator: () => 'card-${++sequence}',
      now: () => DateTime.utc(2026, 12, 31, 10, sequence),
    );
  }

  setUp(() {
    temporary = Directory.systemTemp.createTempSync('flics_board_state_');
    repository = CardRepository.open(
      '${temporary.path}${Platform.pathSeparator}board-data',
    );
    sequence = 0;
    controller = buildController();
  });

  tearDown(() {
    controller.dispose();
    if (temporary.existsSync()) {
      temporary.deleteSync(recursive: true);
    }
  });

  test('新增卡片进入待整理区，重新加载后仍然存在', () async {
    final created = await controller.createCard(
      text: '买牛奶',
      placement: CardPlacement.tray,
    );

    expect(controller.trayCards.map((card) => card.id), [created.id]);
    final reloaded = buildController();
    await reloaded.load();
    expect(reloaded.trayCards.single.text, '买牛奶');
    reloaded.dispose();
  });

  test('编辑、勾选、移动到板子都会保存，勾选不改变坐标', () async {
    final created = await controller.createCard(
      text: '买牛奶',
      placement: CardPlacement.tray,
    );
    await controller.commitText(created.id, '买牛奶和面包');
    await controller.toggleDone(created.id);
    await controller.moveToBoard(created.id, 123.5, -45.25);
    await controller.moveCard(created.id, 180, 70);

    final reloaded = buildController();
    await reloaded.load();
    final card = reloaded.boardCards.single;
    expect(card.text, '买牛奶和面包');
    expect(card.done, isTrue);
    expect(card.x, 180);
    expect(card.y, 70);
    reloaded.dispose();
  });

  test('板子草稿提交后保存，空草稿离开后不留卡片文件', () async {
    final draft = controller.createBoardDraft(x: 42, y: 84);
    expect(controller.isDraft(draft.id), isTrue);
    expect(File(repository.pathFor(draft.id)).existsSync(), isFalse);

    await controller.commitText(draft.id, '周末去爬山');
    expect(controller.isDraft(draft.id), isFalse);
    expect(controller.byId(draft.id)!.text, '周末去爬山');
    expect(File(repository.pathFor(draft.id)).existsSync(), isTrue);

    final empty = controller.createBoardDraft(x: 300, y: 200);
    await controller.commitText(empty.id, '   ');
    expect(controller.byId(empty.id), isNull);
    expect(File(repository.pathFor(empty.id)).existsSync(), isFalse);
  });

  test('删除进入回收站，恢复回原位置，清空后永久删除', () async {
    final created = await controller.createCard(
      text: '想法',
      placement: CardPlacement.board,
      x: 25,
      y: 60,
    );

    await controller.deleteCard(created.id);
    expect(controller.boardCards, isEmpty);
    expect(controller.trashedCards.single.placement, CardPlacement.board);

    await controller.restoreCard(created.id);
    expect(controller.boardCards.single.x, 25);
    expect(controller.boardCards.single.y, 60);

    await controller.deleteCard(created.id);
    await controller.emptyTrash();
    expect(controller.trashedCards, isEmpty);
    expect(controller.byId(created.id), isNull);
    expect(File(repository.pathFor(created.id)).existsSync(), isFalse);
  });

  test('搜索只匹配板子上未删除卡片，且不区分大小写', () async {
    await controller.createCard(
      text: 'Milk 在板子上',
      placement: CardPlacement.board,
      x: 10,
      y: 20,
    );
    final tray = await controller.createCard(
      text: 'milk 在待整理区',
      placement: CardPlacement.tray,
    );
    final deleted = await controller.createCard(
      text: 'milk 已删除',
      placement: CardPlacement.board,
    );
    await controller.deleteCard(deleted.id);

    final results = controller.searchBoard('MILK');
    expect(results.map((card) => card.text), ['Milk 在板子上']);
    expect(results.map((card) => card.id), isNot(contains(tray.id)));
    expect(controller.searchBoard('  '), isEmpty);
  });
}
