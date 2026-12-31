import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flics_thing/data/card_repository.dart';
import 'package:flics_thing/domain/card.dart';

Card _card(String id, String text) {
  return Card(
    id: id,
    text: text,
    done: false,
    placement: CardPlacement.tray,
    x: 0,
    y: 0,
    createdAt: DateTime.utc(2026, 12, 31),
  );
}

void main() {
  late Directory temporary;

  setUp(() {
    temporary = Directory.systemTemp.createTempSync('flics_card_repo_');
  });

  tearDown(() {
    if (temporary.existsSync()) {
      temporary.deleteSync(recursive: true);
    }
  });

  test('首次打开创建本地 Git 仓库和初始提交', () {
    final root = '${temporary.path}/board-data';
    CardRepository.open(root);

    final log = Process.runSync('git', ['-C', root, 'log', '--oneline']);
    expect(log.exitCode, 0, reason: '${log.stderr}');
    expect(log.stdout.toString(), contains('Initialize board'));
  });

  test('保存、覆盖、重新打开读取与永久删除', () async {
    final root = '${temporary.path}/board-data';
    final repository = CardRepository.open(root);
    await repository.save(_card('one', '买牛奶\n周末去爬山'));
    await repository.save(
      _card('one', '买牛奶\n周末去爬山').copyWith(done: true, x: 12.5),
    );
    await repository.save(_card('two', '想法'));
    await repository.permanentDelete('two');

    final reopened = CardRepository.open(root);
    final cards = reopened.loadAll();

    expect(cards, hasLength(1));
    expect(cards.single.text, '买牛奶\n周末去爬山');
    expect(cards.single.done, isTrue);
    expect(cards.single.x, 12.5);
    expect(File(reopened.pathFor('two')).existsSync(), isFalse);
  });

  test('两个全新仓库得到同一个确定性初始提交', () {
    final firstRoot = '${temporary.path}/first';
    final secondRoot = '${temporary.path}/second';
    CardRepository.open(firstRoot);
    CardRepository.open(secondRoot);

    String head(String root) {
      final result = Process.runSync('git', ['-C', root, 'rev-parse', 'HEAD']);
      expect(result.exitCode, 0);
      return result.stdout.toString().trim();
    }

    expect(head(firstRoot), head(secondRoot));
  });
}
