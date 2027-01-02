import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:git_dart/git_dart.dart';
import 'package:path/path.dart' as p;

import 'system_proxy.dart';
import 'sync_types.dart';

class GitSyncEngine implements SyncEngine {
  GitSyncEngine({this.runInIsolate = true});

  final bool runInIsolate;

  @override
  Future<SyncResult> sync({
    required String repoPath,
    required SyncCredentials credentials,
  }) {
    if (!runInIsolate) {
      return Future.sync(() => _sync(repoPath, credentials));
    }
    return Isolate.run(() {
      installSystemProxy(credentials.proxy);
      return _sync(repoPath, credentials);
    });
  }

  @override
  Future<void> applyConflictResolution({
    required String repoPath,
    required Map<String, String> resolvedFiles,
  }) {
    if (!runInIsolate) {
      return Future.sync(
        () => _applyConflictResolution(repoPath, resolvedFiles),
      );
    }
    return Isolate.run(() => _applyConflictResolution(repoPath, resolvedFiles));
  }
}

Future<SyncResult> _sync(String repoPath, SyncCredentials credentials) async {
  final repository = _openRepository(repoPath);
  try {
    _configureRepository(repository, credentials.repoUrl);
    _commitLocalChanges(repository, '保存本地改动');

    final remote = repository.remotes.named('origin');
    if (remote == null) {
      throw StateError('同步仓库尚未配置');
    }
    final gitCredentials = Credentials(
      username: credentials.username,
      password: credentials.token,
    );

    for (var attempt = 0; attempt < 2; attempt++) {
      await fetch(repository, remote, credentials: gitCredentials);
      final remoteCommit = repository.refs.resolve('refs/remotes/origin/main');

      if (remoteCommit != null) {
        final localCommit = repository.headId;
        if (localCommit == null) {
          throw StateError('本地仓库没有提交');
        }
        if (_isUnrelatedHistory(repository, localCommit, remoteCommit)) {
          _rebaseLocalHistory(
            repository,
            localCommit,
            remoteCommit,
            author: _identity(),
          );
        }
        if (localCommit != remoteCommit) {
          final mergeResult = merge(
            repository,
            remoteCommit,
            message: '合并远端卡片改动',
            author: _identity(),
            noVerify: true,
          );
          if (mergeResult.outcome == MergeOutcome.conflicted) {
            return SyncResult(
              outcome: SyncOutcome.conflict,
              completedAt: DateTime.now(),
              conflicts: _readConflicts(repository, mergeResult.conflicts),
            );
          }
          if (mergeResult.outcome == MergeOutcome.fastForward &&
              mergeResult.commit != null) {
            repository.refs.write(
              'refs/heads/main',
              mergeResult.commit!,
              reflogMessage: 'merge: fast-forward',
            );
            repository.refs.writeSymbolic('HEAD', 'refs/heads/main');
          } else if (mergeResult.outcome == MergeOutcome.merged) {
            _normalizeMergedCardNewlines(repository, mergeResult.updated);
          }
        }
      }

      final pushed = await push(
        repository,
        remote,
        branches: const ['main'],
        credentials: gitCredentials,
        noVerify: true,
      );
      if (pushed.ok) {
        return SyncResult(
          outcome: SyncOutcome.success,
          completedAt: DateTime.now(),
        );
      }
      if (attempt == 1) {
        final reasons = pushed.rejected
            .map(
              (status) =>
                  '${status.ref}: ${status.rejected ?? '未知原因'} '
                  '(from ${status.from?.hex.substring(0, 8)})',
            )
            .join('；');
        throw StateError('推送被拒绝：$reasons');
      }
    }
    throw StateError('同步失败');
  } finally {
    repository.close();
  }
}

bool _isUnrelatedHistory(
  Repository repository,
  ObjectId localCommit,
  ObjectId remoteCommit,
) {
  return mergeBases(repository, localCommit, remoteCommit).isEmpty;
}

void _rebaseLocalHistory(
  Repository repository,
  ObjectId localCommit,
  ObjectId remoteCommit, {
  required Identity author,
}) {
  reset(repository, remoteCommit, mode: ResetMode.hard);
  final localChanges = repository.status(
    includeUntracked: true,
    trustStatCache: false,
    collapseUntrackedDirectories: false,
  );
  final staged = <String>{};
  for (final entry in localChanges.entries) {
    if (_isSyncedPath(entry.path)) {
      staged.add(entry.path);
    }
    if (entry.oldPath != null && _isSyncedPath(entry.oldPath!)) {
      staged.add(entry.oldPath!);
    }
  }
  if (staged.isEmpty) {
    return;
  }
  for (final path in staged) {
    repository.stage(path);
  }
  repository.commitIndex(
    message: '采用远端历史后保存本地卡片',
    author: author,
    committer: author,
    noVerify: true,
    sign: false,
  );
}

void _normalizeMergedCardNewlines(
  Repository repository,
  List<String> updatedPaths,
) {
  final head = repository.headCommit;
  final workTree = repository.workTree;
  if (head == null || workTree == null || head.parents.length < 2) {
    return;
  }
  final ours = head.parents[0].hex;
  final theirs = head.parents[1].hex;
  final changed = <String>[];
  for (final path in updatedPaths.where((path) => path.endsWith('.card'))) {
    final mergedBytes = repository.readFile(path, revision: 'HEAD');
    final oursBytes = repository.readFile(path, revision: ours);
    final theirsBytes = repository.readFile(path, revision: theirs);
    if (mergedBytes == null || oursBytes == null || theirsBytes == null) {
      continue;
    }
    final merged = utf8.decode(mergedBytes);
    final ourText = utf8.decode(oursBytes);
    final theirText = utf8.decode(theirsBytes);
    if (merged.endsWith('\n') &&
        !ourText.endsWith('\n') &&
        !theirText.endsWith('\n')) {
      final file = File(p.join(workTree, path.replaceAll('/', p.separator)));
      file.writeAsStringSync(merged.substring(0, merged.length - 1));
      changed.add(path);
    }
  }
  if (changed.isEmpty) {
    return;
  }
  for (final path in changed) {
    repository.stage(path);
  }
  repository.commitIndex(
    message: '保留卡片末尾格式',
    author: _identity(),
    committer: _identity(),
    noVerify: true,
    sign: false,
  );
}

void _configureRepository(Repository repository, String remoteUrl) {
  final writer = ConfigWriter(repository.gitDirectory);
  writer.set('user.name', "Note and Note", ConfigScope.local);
  writer.set('user.email', 'flics-thing@local', ConfigScope.local);
  writer.set('commit.gpgSign', 'false', ConfigScope.local);
  repository.reloadConfig();

  final existing = repository.remotes.named('origin');
  if (existing == null) {
    repository.remotes.add('origin', remoteUrl);
  } else if (existing.url != remoteUrl) {
    repository.remotes.remove('origin');
    repository.remotes.add('origin', remoteUrl);
  }
}

void _commitLocalChanges(Repository repository, String message) {
  if (repository.isMerging || (repository.index?.hasConflicts ?? false)) {
    return;
  }
  final status = repository.status(
    includeUntracked: true,
    trustStatCache: false,
    collapseUntrackedDirectories: false,
  );
  if (status.entries.isEmpty) {
    return;
  }
  final paths = <String>{};
  for (final entry in status.entries) {
    if (_isSyncedPath(entry.path)) {
      paths.add(entry.path);
    }
    if (entry.oldPath != null && _isSyncedPath(entry.oldPath!)) {
      paths.add(entry.oldPath!);
    }
  }
  if (paths.isEmpty) {
    return;
  }
  for (final path in paths) {
    repository.stage(path);
  }
  repository.commitIndex(
    message: message,
    author: _identity(),
    committer: _identity(),
    noVerify: true,
    sign: false,
  );
}

bool _isSyncedPath(String path) {
  final normalized = path.replaceAll('\\', '/');
  final isCard =
      normalized.startsWith('board/cards/') && normalized.endsWith('.card');
  final isBoard =
      normalized.startsWith('board/boards/') && normalized.endsWith('.board');
  return isCard || isBoard;
}

List<CardConflict> _readConflicts(Repository repository, List<String> paths) {
  final mergeHead = repository.mergeHead;
  final workTree = repository.workTree;
  if (mergeHead == null || workTree == null) {
    return const [];
  }
  final result = <CardConflict>[];
  for (final relativePath in paths) {
    final localBytes = repository.readFile(relativePath, revision: 'HEAD');
    final remoteBytes = repository.readFile(
      relativePath,
      revision: mergeHead.hex,
    );
    final file = File(
      p.join(workTree, relativePath.replaceAll('/', p.separator)),
    );
    final marked = file.existsSync() ? file.readAsStringSync() : '';
    result.add(
      CardConflict(
        cardId: p.basenameWithoutExtension(relativePath),
        relativePath: relativePath,
        localText: localBytes == null ? '' : utf8.decode(localBytes),
        remoteText: remoteBytes == null ? '' : utf8.decode(remoteBytes),
        markedText: marked,
      ),
    );
  }
  return result;
}

void _applyConflictResolution(
  String repoPath,
  Map<String, String> resolvedFiles,
) {
  final repository = _openRepository(repoPath);
  final workTree = repository.workTree!;
  try {
    for (final entry in resolvedFiles.entries) {
      final relativePath = entry.key.replaceAll('\\', '/');
      final file = File(
        p.join(workTree, relativePath.replaceAll('/', p.separator)),
      );
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(entry.value, flush: true);
      repository.stage(relativePath);
    }
    if (repository.index?.hasConflicts ?? false) {
      throw StateError('仍有未处理的冲突');
    }
    repository.commitIndex(
      message: '解决同步冲突',
      author: _identity(),
      committer: _identity(),
      noVerify: true,
      sign: false,
    );
  } finally {
    repository.close();
  }
}

Identity _identity() {
  final now = DateTime.now().toUtc();
  return Identity(
    name: "Note and Note",
    email: 'flics-thing@local',
    seconds: now.millisecondsSinceEpoch ~/ 1000,
    timezone: '+0000',
  );
}

Repository _openRepository(String repoPath) {
  final root = p.normalize(p.absolute(repoPath));
  final gitDirectory = p.join(root, '.git');
  if (!Directory(gitDirectory).existsSync()) {
    throw StateError('本地数据目录不是 Git 仓库');
  }
  return Repository.at(gitDirectory, workTree: root);
}
