import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

enum WidgetModeSide { left, right }

class WidgetModeConfig {
  const WidgetModeConfig({
    this.boardId = 'default',
    this.width = 360,
    this.height = 520,
    this.side = WidgetModeSide.right,
    this.floatOnTop = false,
  });

  final String boardId;
  final double width;
  final double height;
  final WidgetModeSide side;
  final bool floatOnTop;

  WidgetModeConfig copyWith({
    String? boardId,
    double? width,
    double? height,
    WidgetModeSide? side,
    bool? floatOnTop,
  }) {
    return WidgetModeConfig(
      boardId: boardId ?? this.boardId,
      width: width ?? this.width,
      height: height ?? this.height,
      side: side ?? this.side,
      floatOnTop: floatOnTop ?? this.floatOnTop,
    );
  }

  Map<String, Object> toJson() => <String, Object>{
    'boardId': boardId,
    'width': width,
    'height': height,
    'side': side == WidgetModeSide.left ? 'left' : 'right',
    'floatOnTop': floatOnTop,
  };

  static WidgetModeConfig fromJson(Map<String, Object?> json) {
    final boardId = json['boardId'];
    if (boardId is! String || boardId.isEmpty) {
      throw const FormatException('boardId 无效');
    }
    final width = json['width'];
    if (width is! num || !width.isFinite || width < 240 || width > 800) {
      throw const FormatException('width 无效');
    }
    final height = json['height'];
    if (height is! num || !height.isFinite || height < 320 || height > 1000) {
      throw const FormatException('height 无效');
    }
    final side = json['side'];
    if (side == 'left') {
      // ok
    } else if (side != 'right') {
      throw const FormatException('side 无效');
    }
    final floatOnTop = json['floatOnTop'];
    if (floatOnTop is! bool) {
      throw const FormatException('floatOnTop 无效');
    }
    return WidgetModeConfig(
      boardId: boardId,
      width: width.toDouble(),
      height: height.toDouble(),
      side: side == 'left' ? WidgetModeSide.left : WidgetModeSide.right,
      floatOnTop: floatOnTop,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is WidgetModeConfig &&
      other.boardId == boardId &&
      other.width == width &&
      other.height == height &&
      other.side == side &&
      other.floatOnTop == floatOnTop;

  @override
  int get hashCode => Object.hash(boardId, width, height, side, floatOnTop);
}

class WidgetModeConfigStore {
  WidgetModeConfigStore(this.filePath);

  final String filePath;

  WidgetModeConfig load() {
    final file = File(filePath);
    if (!file.existsSync()) {
      return const WidgetModeConfig();
    }
    try {
      final decoded = jsonDecode(file.readAsStringSync());
      if (decoded is Map<String, Object?>) {
        return WidgetModeConfig.fromJson(
          Map<String, Object?>.from(decoded),
        );
      }
    } on Object {
      return const WidgetModeConfig();
    }
    return const WidgetModeConfig();
  }

  void save(WidgetModeConfig config) {
    final file = File(filePath);
    file.parent.createSync(recursive: true);
    final temporary = File(
      '${file.path}.${DateTime.now().microsecondsSinceEpoch}.tmp',
    );
    try {
      temporary.writeAsStringSync(
        const JsonEncoder.withIndent('  ').convert(config.toJson()),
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

  static String pathForSupportDirectory(String supportDirectory) =>
      p.join(supportDirectory, 'widget-mode-config.json');
}
