import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flics_thing/data/sync_config_store.dart';
import 'package:flics_thing/ui/sync_settings_page.dart';

import '../support/fakes.dart';

class _SettingsHost extends StatefulWidget {
  const _SettingsHost({
    required this.configStore,
    required this.secretStore,
    required this.onSaved,
  });

  final SyncConfigStore configStore;
  final MemorySecretStore secretStore;
  final Future<void> Function() onSaved;

  @override
  State<_SettingsHost> createState() => _SettingsHostState();
}

class _SettingsHostState extends State<_SettingsHost> {
  Future<void> _open() {
    return Navigator.of(context).push<void>(
      CupertinoPageRoute(
        builder: (_) => SyncSettingsPage(
          configStore: widget.configStore,
          secretStore: widget.secretStore,
          onSaved: widget.onSaved,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return CupertinoPageScaffold(
      child: Center(
        child: CupertinoButton(
          key: const ValueKey('open-settings'),
          onPressed: _open,
          child: const Text('打开设置'),
        ),
      ),
    );
  }
}

void main() {
  testWidgets('校验输入，配置与令牌分存，重开时回显且令牌遮挡', (tester) async {
    final configStore = MemorySyncConfigStore();
    final secretStore = MemorySecretStore();
    var savedCount = 0;

    await tester.pumpWidget(
      testApp(
        _SettingsHost(
          configStore: configStore,
          secretStore: secretStore,
          onSaved: () async => savedCount += 1,
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('open-settings')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('settings-url')),
      'http://gitee.com/example/board.git',
    );
    await tester.enterText(
      find.byKey(const ValueKey('settings-username')),
      'example',
    );
    await tester.enterText(
      find.byKey(const ValueKey('settings-token')),
      'secret-token',
    );
    await tester.tap(find.byKey(const ValueKey('settings-save')));
    await tester.pump();
    expect(find.byKey(const ValueKey('settings-error')), findsOneWidget);
    expect(await configStore.load(), isNull);

    await tester.enterText(
      find.byKey(const ValueKey('settings-url')),
      'https://gitee.com/example/board.git',
    );
    await tester.tap(find.byKey(const ValueKey('settings-save')));
    await tester.pumpAndSettle();

    expect(savedCount, 1);
    expect(secretStore.token, 'secret-token');
    final SyncConfig? config = configStore.config;
    expect(config!.repoUrl, 'https://gitee.com/example/board.git');
    expect(config.username, 'example');

    await tester.tap(find.byKey(const ValueKey('open-settings')));
    await tester.pumpAndSettle();
    final urlField = tester.widget<CupertinoTextField>(
      find.byKey(const ValueKey('settings-url')),
    );
    final usernameField = tester.widget<CupertinoTextField>(
      find.byKey(const ValueKey('settings-username')),
    );
    final tokenField = tester.widget<CupertinoTextField>(
      find.byKey(const ValueKey('settings-token')),
    );
    expect(urlField.controller!.text, 'https://gitee.com/example/board.git');
    expect(usernameField.controller!.text, 'example');
    expect(tokenField.controller!.text, isEmpty);
    expect(tokenField.obscureText, isTrue);
    expect(tokenField.placeholder, contains('留空保持不变'));

    await tester.pumpWidget(const SizedBox.shrink());
  });
}
