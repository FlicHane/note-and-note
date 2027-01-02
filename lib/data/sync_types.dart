class SyncCredentials {
  const SyncCredentials({
    required this.repoUrl,
    required this.username,
    required this.token,
    this.proxy,
  });

  final String repoUrl;
  final String username;
  final String token;
  final Map<String, Object?>? proxy;

  @override
  String toString() =>
      'SyncCredentials(repoUrl: $repoUrl, username: $username, token: …)';
}

enum SyncOutcome { success, conflict }

class CardConflict {
  const CardConflict({
    required this.cardId,
    required this.relativePath,
    required this.localText,
    required this.remoteText,
    required this.markedText,
  });

  final String cardId;
  final String relativePath;
  final String localText;
  final String remoteText;
  final String markedText;
}

class SyncResult {
  const SyncResult({
    required this.outcome,
    required this.completedAt,
    this.conflicts = const [],
  });

  final SyncOutcome outcome;
  final DateTime completedAt;
  final List<CardConflict> conflicts;

  bool get hasConflict => outcome == SyncOutcome.conflict;
}

abstract class SyncEngine {
  Future<SyncResult> sync({
    required String repoPath,
    required SyncCredentials credentials,
  });

  Future<void> applyConflictResolution({
    required String repoPath,
    required Map<String, String> resolvedFiles,
  });
}
