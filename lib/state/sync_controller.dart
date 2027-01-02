import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../data/card_repository.dart';
import '../data/secret_store.dart';
import '../data/system_proxy.dart';
import '../data/sync_config_store.dart';
import '../data/sync_types.dart';
import 'board_controller.dart';

enum SyncPhase { unconfigured, idle, syncing, success, failed, conflict }

class SyncController extends ChangeNotifier {
  SyncController({
    required this.repository,
    required this.boardController,
    required this.configStore,
    required this.secretStore,
    required this.engine,
    this.debounceDuration = const Duration(milliseconds: 700),
    this.retryBaseDelay = const Duration(seconds: 4),
    this.retryMaxDelay = const Duration(seconds: 60),
  });

  final CardRepository repository;
  final BoardController boardController;
  final SyncConfigStore configStore;
  final SecretStore secretStore;
  final SyncEngine engine;
  final Duration debounceDuration;
  final Duration retryBaseDelay;
  final Duration retryMaxDelay;

  SyncPhase _phase = SyncPhase.idle;
  String? _message;
  DateTime? _lastSuccessAt;
  bool _syncing = false;
  bool _pendingSync = false;
  bool _disposed = false;
  Timer? _debounceTimer;
  Timer? _retryTimer;
  Duration? _nextRetryDelay;
  List<CardConflict> _conflicts = [];
  final Map<String, String> _resolvedFiles = {};
  SyncConfig? _config;

  SyncPhase get phase => _phase;
  String? get message => _message;
  DateTime? get lastSuccessAt => _lastSuccessAt;
  List<CardConflict> get conflicts => List.unmodifiable(_conflicts);
  CardConflict? get activeConflict =>
      _conflicts.isEmpty ? null : _conflicts.first;
  bool get isSyncing => _syncing || _phase == SyncPhase.syncing;

  Future<void> initialize() async {
    _config = await configStore.load();
    if (_config == null) {
      _setPhase(SyncPhase.unconfigured, '尚未配置同步仓库');
      return;
    }
    final token = await secretStore.readToken();
    if (token == null || token.isEmpty) {
      _setPhase(SyncPhase.unconfigured, '请填写访问令牌');
      return;
    }
    await syncNow(manual: false);
  }

  Future<void> onAppResumed() async {
    if (_phase == SyncPhase.conflict || _syncing) {
      return;
    }
    await syncNow(manual: false);
  }

  Future<void> reloadConfiguration() async {
    _config = await configStore.load();
    _retryTimer?.cancel();
    _nextRetryDelay = null;
    await syncNow(manual: true);
  }

  void onLocalChange() {
    if (_phase == SyncPhase.conflict) {
      return;
    }
    _debounceTimer?.cancel();
    _debounceTimer = Timer(debounceDuration, () {
      unawaited(syncNow(manual: false, fromDebounce: true));
    });
  }

  Future<void> syncNow({bool manual = true, bool fromDebounce = false}) async {
    if (_disposed || _phase == SyncPhase.conflict) {
      return;
    }
    if (_syncing) {
      _pendingSync = true;
      return;
    }
    _debounceTimer?.cancel();
    _retryTimer?.cancel();

    final config = _config ?? await configStore.load();
    _config = config;
    if (config == null) {
      _setPhase(SyncPhase.unconfigured, '尚未配置同步仓库');
      return;
    }
    final token = await secretStore.readToken();
    if (token == null || token.isEmpty) {
      _setPhase(SyncPhase.unconfigured, '请填写访问令牌');
      return;
    }

    _syncing = true;
    _setPhase(SyncPhase.syncing, '正在同步…');
    try {
      final result = await engine.sync(
        repoPath: repository.rootPath,
        credentials: SyncCredentials(
          repoUrl: config.repoUrl,
          username: config.username,
          token: token,
          proxy: SystemProxy.cached?.toMessage(),
        ),
      );
      if (result.hasConflict) {
        _conflicts = [...result.conflicts];
        _resolvedFiles.clear();
        _syncing = false;
        _setPhase(SyncPhase.conflict, '有卡片需要处理冲突');
        return;
      }

      _lastSuccessAt = result.completedAt;
      _nextRetryDelay = null;
      if (!fromDebounce || _pendingSync) {
        await boardController.load();
      }
      _syncing = false;
      _setPhase(SyncPhase.success, '同步成功');

      if (_pendingSync) {
        _pendingSync = false;
        unawaited(syncNow(manual: false));
      }
    } on Object catch (error) {
      _syncing = false;
      _setPhase(SyncPhase.failed, friendlySyncError(error));
      _scheduleRetry();
      if (_pendingSync) {
        _pendingSync = false;
      }
    }
  }

  Future<void> keepLocalConflict() async {
    final conflict = activeConflict;
    if (conflict == null) {
      return;
    }
    await resolveConflictWithText(conflict.localText);
  }

  Future<void> useRemoteConflict() async {
    final conflict = activeConflict;
    if (conflict == null) {
      return;
    }
    await resolveConflictWithText(conflict.remoteText);
  }

  Future<void> resolveConflictWithText(String text) async {
    final conflict = activeConflict;
    if (conflict == null) {
      return;
    }
    _resolvedFiles[conflict.relativePath] = text;
    _conflicts = _conflicts.sublist(1);
    if (_conflicts.isNotEmpty) {
      notifyListeners();
      return;
    }

    _syncing = true;
    _setPhase(SyncPhase.syncing, '正在保存冲突处理结果…');
    final files = Map<String, String>.from(_resolvedFiles);
    _resolvedFiles.clear();
    try {
      await engine.applyConflictResolution(
        repoPath: repository.rootPath,
        resolvedFiles: files,
      );
      await boardController.load();
      _syncing = false;
      await syncNow(manual: true);
    } on Object catch (error) {
      _syncing = false;
      _setPhase(SyncPhase.failed, '保存冲突处理结果失败：$error');
    }
  }

  void _scheduleRetry() {
    final delay = _nextRetryDelay ?? retryBaseDelay;
    _nextRetryDelay = Duration(
      milliseconds: math.min(
        delay.inMilliseconds * 2,
        retryMaxDelay.inMilliseconds,
      ),
    );
    _retryTimer?.cancel();
    _retryTimer = Timer(delay, () {
      unawaited(syncNow(manual: false));
    });
  }

  void _setPhase(SyncPhase phase, String? message) {
    if (_disposed) {
      return;
    }
    _phase = phase;
    _message = message;
    notifyListeners();
  }

  String friendlySyncError(Object error) {
    final text = error.toString();
    final lower = text.toLowerCase();
    if (lower.contains('authenticationrequired') ||
        lower.contains('credentials') ||
        lower.contains('401') ||
        lower.contains('unauthorized') ||
        lower.contains('403') ||
        lower.contains('forbidden')) {
      return '账号或访问令牌不正确，请检查同步设置';
    }
    if (lower.contains('404') || lower.contains('not found')) {
      return '找不到同步仓库，请检查仓库地址';
    }
    if (error is SocketException ||
        error is TimeoutException ||
        lower.contains('failed host lookup') ||
        lower.contains('connection') ||
        lower.contains('network') ||
        lower.contains('clientexception')) {
      return '网络不可用，稍后会自动重试';
    }
    final cleaned = text.replaceFirst(RegExp(r'^Bad state:\s*'), '').trim();
    return cleaned.isEmpty ? '同步失败，稍后会自动重试' : '同步失败：$cleaned';
  }

  @override
  void dispose() {
    _disposed = true;
    _debounceTimer?.cancel();
    _retryTimer?.cancel();
    super.dispose();
  }
}
