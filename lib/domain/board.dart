import 'dart:convert';
import 'dart:typed_data';

const String defaultBoardId = 'default';
const String defaultBoardName = '我的板子';

class Board {
  const Board({required this.id, required this.name, required this.createdAt});

  final String id;
  final String name;
  final DateTime createdAt;

  Board copyWith({String? name}) {
    return Board(id: id, name: name ?? this.name, createdAt: createdAt);
  }

  @override
  bool operator ==(Object other) =>
      other is Board &&
      other.id == id &&
      other.name == name &&
      other.createdAt == createdAt;

  @override
  int get hashCode => Object.hash(id, name, createdAt);
}

class BoardCodec {
  const BoardCodec._();

  static const String magic = 'flic-board 1';

  static Uint8List encode(Board board) =>
      Uint8List.fromList(utf8.encode(encodeText(board)));

  static String encodeText(Board board) {
    final out = StringBuffer()
      ..writeln(magic)
      ..writeln('id: ${board.id}')
      ..writeln('name: ${board.name}')
      ..writeln('createdAt: ${board.createdAt.toUtc().toIso8601String()}');
    return out.toString();
  }

  static Board decode(List<int> bytes) {
    try {
      return decodeText(utf8.decode(bytes));
    } on FormatException {
      rethrow;
    } on Object catch (error) {
      throw FormatException('板子编码无效: $error');
    }
  }

  static Board decodeText(String source) {
    final lines = source.split('\n');
    if (lines.isEmpty || _trimCr(lines.first) != magic) {
      throw const FormatException('不是 flic-board 1 格式');
    }
    final values = <String, String>{};
    for (var index = 1; index < lines.length; index++) {
      final line = _trimCr(lines[index]);
      if (line.isEmpty) {
        continue;
      }
      final colon = line.indexOf(':');
      if (colon <= 0) {
        throw FormatException('元数据行无效: $line');
      }
      values[line.substring(0, colon).trim()] = line
          .substring(colon + 1)
          .trim();
    }
    String required(String key) {
      final value = values[key];
      if (value == null || value.isEmpty) {
        throw FormatException('缺少元数据: $key');
      }
      return value;
    }

    final id = required('id');
    if (!RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(id)) {
      throw FormatException('板子 id 无效: $id');
    }
    final name = required('name');
    final createdAt = DateTime.tryParse(required('createdAt'));
    if (createdAt == null) {
      throw const FormatException('createdAt 无效');
    }
    return Board(id: id, name: name, createdAt: createdAt);
  }

  static String _trimCr(String line) =>
      line.endsWith('\r') ? line.substring(0, line.length - 1) : line;
}
