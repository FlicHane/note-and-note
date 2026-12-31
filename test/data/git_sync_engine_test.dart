import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flics_thing/data/card_repository.dart';
import 'package:flics_thing/data/git_sync_engine.dart';
import 'package:flics_thing/data/sync_types.dart';
import 'package:flics_thing/domain/card.dart';

Card _card(String id, String text) => Card(
  id: id,
  text: text,
  done: false,
  placement: CardPlacement.board,
  x: 10,
  y: 20,
  createdAt: DateTime.utc(2026, 12, 31),
);

void main() {
  late Directory temporary;
  late String remotePath;
  late CardRepository first;
  late CardRepository second;
  final engine = GitSyncEngine(runInIsolate: false);
  String remoteUrl() => remotePath;

  Future<SyncResult> sync(CardRepository repository) {
    return engine.sync(
      repoPath: repository.rootPath,
      credentials: SyncCredentials(
        repoUrl: remoteUrl(),
        username: 'flic',
        token: 'not-used',
      ),
    );
  }

  setUp(() {
    temporary = Directory.systemTemp.createTempSync('flics_sync_');
    remotePath = '${temporary.path}${Platform.pathSeparator}remote.git';
    final init = Process.runSync('git', [
      'init',
      '--bare',
      '--initial-branch=main',
      remotePath,
    ]);
    expect(init.exitCode, 0, reason: '${init.stderr}');
    first = CardRepository.open(
      '${temporary.path}${Platform.pathSeparator}first',
    );
    second = CardRepository.open(
      '${temporary.path}${Platform.pathSeparator}second',
    );
  });

  tearDown(() {
    if (temporary.existsSync()) {
      temporary.deleteSync(recursive: true);
    }
  });

  test('空远端首次推送，另一副本能拉取', () async {
    await first.save(_card('one', '买牛奶'));

    final firstResult = await sync(first);
    expect(firstResult.outcome, SyncOutcome.success);

    final secondResult = await sync(second);
    expect(secondResult.outcome, SyncOutcome.success);
    expect(second.loadAll().single.text, '买牛奶');
  });

  test('不同卡片自动合并并推送', () async {
    await sync(first);
    await sync(second);
    await first.save(_card('from-first', '甲'));
    await second.save(_card('from-second', '乙'));

    expect((await sync(first)).outcome, SyncOutcome.success);
    expect((await sync(second)).outcome, SyncOutcome.success);
    expect((await sync(first)).outcome, SyncOutcome.success);

    expect(
      first.loadAll().map((card) => card.id),
      containsAll(['from-first', 'from-second']),
    );
    expect(
      second.loadAll().map((card) => card.id),
      containsAll(['from-first', 'from-second']),
    );
  });

  test('同一卡片修改不同行自动合并', () async {
    await first.save(_card('same', '第一行\n中间一行\n最后一行'));
    await sync(first);
    await sync(second);

    final base = second.loadAll().single;
    await first.save(base.copyWith(text: '本机改第一行\n中间一行\n最后一行'));
    await second.save(base.copyWith(text: '第一行\n中间一行\n远端改最后一行'));

    await sync(first);
    expect((await sync(second)).outcome, SyncOutcome.success);
    expect(second.loadAll().single.text, '本机改第一行\n中间一行\n远端改最后一行');
  });

  test('同一行冲突返回两边文本，解决后两边一致', () async {
    await first.save(_card('same', '第一行\n第二行\n第三行'));
    await sync(first);
    await sync(second);

    final base = second.loadAll().single;
    await first.save(base.copyWith(text: '第一行\n远端把第二行改成B\n第三行'));
    await second.save(base.copyWith(text: '第一行\n本机把第二行改成A\n第三行'));

    await sync(first);
    final conflictResult = await sync(second);

    expect(conflictResult.outcome, SyncOutcome.conflict);
    expect(conflictResult.conflicts, hasLength(1));
    final conflict = conflictResult.conflicts.single;
    expect(conflict.localText, contains('本机把第二行改成A'));
    expect(conflict.remoteText, contains('远端把第二行改成B'));
    expect(conflict.markedText, contains('<<<<<<<'));

    await engine.applyConflictResolution(
      repoPath: second.rootPath,
      resolvedFiles: {conflict.relativePath: conflict.localText},
    );
    expect((await sync(second)).outcome, SyncOutcome.success);
    expect((await sync(first)).outcome, SyncOutcome.success);
    expect(first.loadAll().single.text, contains('本机把第二行改成A'));
  });
}
