import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flics_thing/data/sync_config_store.dart';

void main() {
  test('同步配置保存地址和用户名，不包含令牌字段', () async {
    final temporary = Directory.systemTemp.createTempSync('flics_config_');
    addTearDown(() {
      if (temporary.existsSync()) {
        temporary.deleteSync(recursive: true);
      }
    });
    final path = SyncConfigStore.configPathForSupportDirectory(temporary.path);
    final store = SyncConfigStore(path);
    const config = SyncConfig(
      repoUrl: 'https://gitee.com/example/board.git',
      username: 'example',
    );

    await store.save(config);
    final loaded = await store.load();
    final raw = await File(path).readAsString();

    expect(loaded, isNotNull);
    expect(loaded!.repoUrl, config.repoUrl);
    expect(loaded.username, config.username);
    expect(raw, contains('repoUrl'));
    expect(raw, contains('username'));
    expect(raw, isNot(contains('token')));
  });
}
