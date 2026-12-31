import 'dart:async';
import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'app.dart';
import 'data/card_repository.dart';
import 'data/font_settings_store.dart';
import 'data/git_sync_engine.dart';
import 'data/secret_store.dart';
import 'data/sync_config_store.dart';
import 'data/viewport_state_store.dart';
import 'data/widget_mode_config_store.dart';
import 'state/board_controller.dart';
import 'state/font_settings_controller.dart';
import 'state/sync_controller.dart';
import 'state/widget_mode_controller.dart';
import 'state/window_manager_port.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final supportDirectory = await getApplicationSupportDirectory();
  await _migrateLegacySupportDirectory(supportDirectory);
  final repository = CardRepository.open(
    p.join(supportDirectory.path, 'board-data'),
  );
  debugPrint('data dir: ${repository.rootPath}');

  final boardController = BoardController(repository: repository);
  await boardController.load();
  final viewportStateStore = ViewportStateStore(
    ViewportStateStore.pathForSupportDirectory(supportDirectory.path),
  );
  final lastBoardId = viewportStateStore.loadLastBoardId();
  if (lastBoardId != null) {
    boardController.selectBoard(lastBoardId);
  }
  final initialViewport = viewportStateStore.load(
    boardController.currentBoardId,
  );

  final configStore = SyncConfigStore(
    SyncConfigStore.configPathForSupportDirectory(supportDirectory.path),
  );
  final fontSettingsStore = FontSettingsStore(
    FontSettingsStore.pathForSupportDirectory(supportDirectory.path),
  );
  final fontSettingsController = FontSettingsController(
    store: fontSettingsStore,
    initial: await fontSettingsStore.load(),
  );
  final secretStore = FlutterSecretStore();
  final syncController = SyncController(
    repository: repository,
    boardController: boardController,
    configStore: configStore,
    secretStore: secretStore,
    engine: GitSyncEngine(),
  );

  WidgetModeController? widgetModeController;
  if (Platform.isWindows) {
    try {
      widgetModeController = WidgetModeController(
        store: WidgetModeConfigStore(
          WidgetModeConfigStore.pathForSupportDirectory(
            supportDirectory.path,
          ),
        ),
        port: const WindowManagerSystemWindowPort(),
      );
    } on Object catch (error) {
      debugPrint('桌面组件模式不可用: $error');
    }
  }

  runApp(
    FlicsThingApp(
      boardController: boardController,
      syncController: syncController,
      configStore: configStore,
      secretStore: secretStore,
      fontSettingsController: fontSettingsController,
      viewportStateStore: viewportStateStore,
      initialViewport: initialViewport,
      widgetModeController: widgetModeController,
    ),
  );
  unawaited(syncController.initialize());
}

Future<void> _migrateLegacySupportDirectory(Directory target) async {
  if (!Platform.isWindows) {
    return;
  }
  final appData = Platform.environment['APPDATA'];
  if (appData == null || appData.isEmpty) {
    return;
  }
  final legacy = Directory(p.join(appData, 'com.flicsthing', "Flic's thing"));
  if (!await legacy.exists()) {
    return;
  }
  if (await target.exists() && !await target.list(followLinks: false).isEmpty) {
    return;
  }
  await _copyDirectory(legacy, target);
}

Future<void> _copyDirectory(Directory source, Directory target) async {
  await target.create(recursive: true);
  await for (final entity in source.list(followLinks: false)) {
    final destination = p.join(target.path, p.basename(entity.path));
    if (entity is Directory) {
      await _copyDirectory(entity, Directory(destination));
    } else if (entity is File) {
      await entity.copy(destination);
    }
  }
}
