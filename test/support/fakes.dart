import 'package:flutter/cupertino.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flics_thing/data/secret_store.dart';
import 'package:flics_thing/data/sync_config_store.dart';
import 'package:flics_thing/data/sync_types.dart';
import 'package:flics_thing/domain/card.dart';

typedef SyncHandler =
    Future<SyncResult> Function(String repoPath, SyncCredentials credentials);
typedef ResolveHandler =
    Future<void> Function(String repoPath, Map<String, String> resolvedFiles);

class MemorySecretStore implements SecretStore {
  MemorySecretStore([this.token]);

  String? token;

  @override
  Future<String?> readToken() async => token;

  @override
  Future<void> writeToken(String token) async {
    this.token = token;
  }

  @override
  Future<void> deleteToken() async {
    token = null;
  }
}

class MemorySyncConfigStore extends SyncConfigStore {
  MemorySyncConfigStore([this.config]) : super('memory://sync-config.json');

  SyncConfig? config;

  @override
  Future<SyncConfig?> load() async => config;

  @override
  Future<void> save(SyncConfig config) async {
    this.config = config;
  }
}

class ScriptedSyncEngine implements SyncEngine {
  ScriptedSyncEngine({required this.onSync, ResolveHandler? onResolve})
    : onResolve = onResolve ?? _ignoreResolution;

  SyncHandler onSync;
  ResolveHandler onResolve;

  int syncCalls = 0;
  final List<SyncCredentials> credentials = [];
  String? resolvedRepoPath;
  Map<String, String>? resolvedFiles;

  @override
  Future<SyncResult> sync({
    required String repoPath,
    required SyncCredentials credentials,
  }) {
    syncCalls += 1;
    this.credentials.add(credentials);
    return onSync(repoPath, credentials);
  }

  @override
  Future<void> applyConflictResolution({
    required String repoPath,
    required Map<String, String> resolvedFiles,
  }) {
    resolvedRepoPath = repoPath;
    this.resolvedFiles = Map<String, String>.from(resolvedFiles);
    return onResolve(repoPath, resolvedFiles);
  }

  static Future<void> _ignoreResolution(
    String repoPath,
    Map<String, String> resolvedFiles,
  ) async {}
}

Widget testApp(Widget home) {
  return CupertinoApp(
    locale: const Locale('zh', 'CN'),
    supportedLocales: const [Locale('zh', 'CN')],
    localizationsDelegates: const [
      GlobalCupertinoLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
    ],
    home: home,
  );
}

Card sampleCard({
  String id = 'card-1',
  String text = '买牛奶',
  bool done = false,
  CardPlacement placement = CardPlacement.tray,
  double x = 0,
  double y = 0,
  DateTime? createdAt,
  DateTime? deletedAt,
}) {
  return Card(
    id: id,
    text: text,
    done: done,
    placement: placement,
    x: x,
    y: y,
    createdAt: createdAt ?? DateTime.utc(2026, 12, 31, 8),
    deletedAt: deletedAt,
  );
}

SyncResult successfulSync([DateTime? completedAt]) {
  return SyncResult(
    outcome: SyncOutcome.success,
    completedAt: completedAt ?? DateTime.utc(2026, 12, 31, 9, 5),
  );
}
