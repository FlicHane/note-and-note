import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

class SyncConfig {
  const SyncConfig({required this.repoUrl, required this.username});

  final String repoUrl;
  final String username;

  Map<String, Object> toJson() => {'repoUrl': repoUrl, 'username': username};

  static SyncConfig fromJson(Map<String, Object?> json) {
    final repoUrl = json['repoUrl'];
    final username = json['username'];
    if (repoUrl is! String || username is! String) {
      throw const FormatException('同步配置格式无效');
    }
    return SyncConfig(repoUrl: repoUrl, username: username);
  }
}

class SyncConfigStore {
  SyncConfigStore(this.filePath) : _inMemory = false;

  SyncConfigStore.inMemory() : filePath = '', _inMemory = true;

  final String filePath;
  final bool _inMemory;
  SyncConfig? _memoryConfig;

  Future<SyncConfig?> load() async {
    if (_inMemory) {
      return _memoryConfig;
    }
    final file = File(filePath);
    if (!file.existsSync()) {
      return null;
    }
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map<String, Object?>) {
        throw const FormatException('同步配置格式无效');
      }
      return SyncConfig.fromJson(decoded);
    } on Object {
      return null;
    }
  }

  Future<void> save(SyncConfig config) async {
    if (_inMemory) {
      _memoryConfig = config;
      return;
    }
    final file = File(filePath);
    await file.parent.create(recursive: true);
    final temporary = File(
      '${file.path}.${DateTime.now().microsecondsSinceEpoch}.tmp',
    );
    try {
      await temporary.writeAsString(
        const JsonEncoder.withIndent('  ').convert(config.toJson()),
        flush: true,
      );
      try {
        await temporary.rename(file.path);
      } on FileSystemException {
        if (file.existsSync()) {
          await file.delete();
        }
        await temporary.rename(file.path);
      }
    } finally {
      if (temporary.existsSync()) {
        await temporary.delete();
      }
    }
  }

  static String configPathForSupportDirectory(String supportDirectory) =>
      p.join(supportDirectory, 'sync-config.json');
}
