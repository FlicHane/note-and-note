import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

class BoardViewportState {
  const BoardViewportState({
    this.offsetX = 0,
    this.offsetY = 0,
    this.scale = 1,
  });

  final double offsetX;
  final double offsetY;
  final double scale;

  Map<String, Object> toJson() => {
    'offsetX': offsetX,
    'offsetY': offsetY,
    'scale': scale,
  };

  static BoardViewportState fromJson(Map<String, Object?> json) {
    final offsetX = json['offsetX'];
    final offsetY = json['offsetY'];
    final scale = json['scale'];
    if (offsetX is! num ||
        !offsetX.isFinite ||
        offsetY is! num ||
        !offsetY.isFinite ||
        scale is! num ||
        !scale.isFinite ||
        scale <= 0) {
      throw const FormatException('视角配置格式无效');
    }
    return BoardViewportState(
      offsetX: offsetX.toDouble(),
      offsetY: offsetY.toDouble(),
      scale: scale.toDouble(),
    );
  }
}

class ViewportStateStore {
  ViewportStateStore(this.filePath);

  final String filePath;

  Map<String, Object?> _readRoot() {
    final file = File(filePath);
    if (!file.existsSync()) {
      return <String, Object?>{};
    }
    try {
      final decoded = jsonDecode(file.readAsStringSync());
      if (decoded is Map<String, Object?>) {
        return Map<String, Object?>.from(decoded);
      }
    } on Object {
      return <String, Object?>{};
    }
    return <String, Object?>{};
  }

  void _writeRoot(Map<String, Object?> root) {
    final file = File(filePath);
    file.parent.createSync(recursive: true);
    final temporary = File(
      '${file.path}.${DateTime.now().microsecondsSinceEpoch}.tmp',
    );
    try {
      temporary.writeAsStringSync(
        const JsonEncoder.withIndent('  ').convert(root),
        flush: true,
      );
      if (file.existsSync()) {
        file.deleteSync();
      }
      temporary.renameSync(file.path);
    } finally {
      if (temporary.existsSync()) {
        temporary.deleteSync();
      }
    }
  }

  BoardViewportState load([String boardId = 'default']) {
    final root = _readRoot();
    final boards = root['boards'];
    if (boards is Map) {
      final entry = boards[boardId];
      if (entry is Map) {
        try {
          return BoardViewportState.fromJson(Map<String, Object?>.from(entry));
        } on Object {
          // fall through to legacy / default state
        }
      }
    }
    if (boardId == 'default') {
      try {
        return BoardViewportState.fromJson(root);
      } on Object {
        // fall through to default state
      }
    }
    return const BoardViewportState();
  }

  void save(BoardViewportState state, [String boardId = 'default']) {
    final root = _readRoot();
    final boards = <String, Object?>{};
    final existing = root['boards'];
    if (existing is Map) {
      for (final entry in existing.entries) {
        boards['${entry.key}'] = entry.value;
      }
    }
    boards[boardId] = state.toJson();
    root['boards'] = boards;
    _writeRoot(root);
  }

  String? loadLastBoardId() {
    final value = _readRoot()['lastBoardId'];
    return value is String && value.isNotEmpty ? value : null;
  }

  void saveLastBoardId(String boardId) {
    final root = _readRoot();
    root['lastBoardId'] = boardId;
    _writeRoot(root);
  }

  static String pathForSupportDirectory(String supportDirectory) =>
      p.join(supportDirectory, 'board-viewport.json');
}
