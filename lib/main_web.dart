import 'dart:async';

import 'package:flutter/cupertino.dart';

import 'app.dart';
import 'data/card_repository.dart';
import 'data/secret_store.dart';
import 'data/sync_config_store.dart';
import 'data/sync_types.dart';
import 'state/board_controller.dart';
import 'state/font_settings_controller.dart';
import 'state/sync_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final repository = CardRepository.inMemory();
  final boardController = BoardController(repository: repository);
  await boardController.load();

  final configStore = SyncConfigStore.inMemory();
  final secretStore = _MemorySecretStore();
  final syncController = SyncController(
    repository: repository,
    boardController: boardController,
    configStore: configStore,
    secretStore: secretStore,
    engine: _WebSyncEngine(),
  );

  runApp(
    FlicsThingApp(
      boardController: boardController,
      syncController: syncController,
      configStore: configStore,
      secretStore: secretStore,
      fontSettingsController: FontSettingsController(),
    ),
  );
  unawaited(syncController.initialize());
}

class _MemorySecretStore implements SecretStore {
  String? _token;

  @override
  Future<String?> readToken() async => _token;

  @override
  Future<void> writeToken(String token) async {
    _token = token;
  }

  @override
  Future<void> deleteToken() async {
    _token = null;
  }
}

class _WebSyncEngine implements SyncEngine {
  @override
  Future<SyncResult> sync({
    required String repoPath,
    required SyncCredentials credentials,
  }) {
    throw UnsupportedError('Web 预览暂不支持 Git 同步');
  }

  @override
  Future<void> applyConflictResolution({
    required String repoPath,
    required Map<String, String> resolvedFiles,
  }) {
    throw UnsupportedError('Web 预览暂不支持 Git 同步');
  }
}
