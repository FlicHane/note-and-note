import 'dart:convert';
import 'dart:typed_data';

import 'board.dart';
import 'card.dart';

class CardCodec {
  const CardCodec._();

  static const String magic = 'flic-card 1';

  static Uint8List encode(Card card) =>
      Uint8List.fromList(utf8.encode(encodeText(card)));

  static String encodeText(Card card) {
    final out = StringBuffer()
      ..writeln(magic)
      ..writeln('id: ${card.id}')
      ..writeln('done: ${card.done}')
      ..writeln('kind: ${card.kind.wireName}')
      ..writeln('boardId: ${card.boardId}')
      ..writeln('parentId: ${card.parentId ?? ''}')
      ..writeln('order: ${card.siblingOrder}')
      ..writeln(
        'arrows: ${card.arrows.map((arrow) => '${arrow.sourceSide.wireName}:${arrow.targetId}').join(',')}',
      )
      ..writeln('placement: ${card.placement.wireName}')
      ..writeln('x: ${card.x}')
      ..writeln('y: ${card.y}')
      ..writeln('width: ${card.width ?? ''}')
      ..writeln('height: ${card.height ?? ''}')
      ..writeln('createdAt: ${card.createdAt.toUtc().toIso8601String()}')
      ..writeln('deletedAt: ${card.deletedAt?.toUtc().toIso8601String() ?? ''}')
      ..writeln('---')
      ..write(card.text);
    return out.toString();
  }

  static Card decode(List<int> bytes) {
    try {
      return decodeText(utf8.decode(bytes));
    } on FormatException {
      rethrow;
    } on Object catch (error) {
      throw FormatException('卡片编码无效: $error');
    }
  }

  static Card decodeText(String source) {
    final lines = source.split('\n');
    if (lines.isEmpty || _trimCr(lines.first) != magic) {
      throw const FormatException('不是 flic-card 1 格式');
    }

    var separator = -1;
    final values = <String, String>{};
    for (var index = 1; index < lines.length; index++) {
      final line = _trimCr(lines[index]);
      if (line == '---') {
        separator = index;
        break;
      }
      final colon = line.indexOf(':');
      if (colon <= 0) {
        throw FormatException('元数据行无效: $line');
      }
      values[line.substring(0, colon).trim()] = line
          .substring(colon + 1)
          .trim();
    }
    if (separator < 0) {
      throw const FormatException('缺少 --- 分隔线');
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
      throw FormatException('卡片 id 无效: $id');
    }
    final doneText = required('done');
    final done = switch (doneText) {
      'true' => true,
      'false' => false,
      _ => throw FormatException('done 无效: $doneText'),
    };
    final x = double.tryParse(required('x'));
    final y = double.tryParse(required('y'));
    if (x == null || !x.isFinite || y == null || !y.isFinite) {
      throw const FormatException('x 或 y 无效');
    }
    double? optionalSize(String key) {
      final value = values[key] ?? '';
      if (value.isEmpty) {
        return null;
      }
      final parsed = double.tryParse(value);
      if (parsed == null || !parsed.isFinite || parsed <= 0) {
        throw FormatException('$key 无效');
      }
      return parsed;
    }

    final kindText = values['kind'] ?? '';
    final kind = kindText.isEmpty ? CardKind.todo : CardKind.parse(kindText);
    final width = optionalSize('width');
    final height = optionalSize('height');
    final parentText = values['parentId'] ?? '';
    final parentId = parentText.isEmpty ? null : parentText;
    if (parentId != null) {
      if (!RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(parentId)) {
        throw FormatException('父卡 id 无效: $parentId');
      }
      if (parentId == id) {
        throw const FormatException('卡片不能挂载到自己');
      }
    }
    final orderText = values['order'] ?? '';
    final siblingOrder = orderText.isEmpty ? 0 : int.tryParse(orderText);
    if (siblingOrder == null) {
      throw const FormatException('order 无效');
    }
    final arrows = <CardArrow>[];
    final seenArrowTargets = <String>{};
    final arrowsText = values['arrows'] ?? '';
    if (arrowsText.isNotEmpty) {
      for (final raw in arrowsText.split(',')) {
        final parts = raw.trim().split(':');
        if (parts.length != 2) {
          throw FormatException('箭头格式无效: $raw');
        }
        final side = ArrowSide.parse(parts[0].trim());
        final targetId = parts[1].trim();
        if (!RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(targetId)) {
          throw FormatException('箭头目标 id 无效: $targetId');
        }
        if (targetId == id) {
          throw const FormatException('卡片不能指向自己');
        }
        if (!seenArrowTargets.add(targetId)) {
          throw FormatException('重复的箭头目标: $targetId');
        }
        arrows.add(CardArrow(targetId: targetId, sourceSide: side));
      }
    }
    final createdAt = DateTime.tryParse(required('createdAt'));
    if (createdAt == null) {
      throw const FormatException('createdAt 无效');
    }
    final deletedText = values['deletedAt'] ?? '';
    final deletedAt = deletedText.isEmpty
        ? null
        : DateTime.tryParse(deletedText);
    if (deletedText.isNotEmpty && deletedAt == null) {
      throw const FormatException('deletedAt 无效');
    }

    final body = separator + 1 < lines.length
        ? lines.sublist(separator + 1).join('\n')
        : '';

    final boardText = values['boardId'] ?? '';
    final boardId = boardText.isEmpty ? defaultBoardId : boardText;
    if (!RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(boardId)) {
      throw FormatException('boardId 无效: $boardId');
    }

    return Card(
      id: id,
      text: body,
      done: done,
      kind: kind,
      placement: CardPlacement.parse(required('placement')),
      x: x,
      y: y,
      width: width,
      height: height,
      parentId: parentId,
      siblingOrder: siblingOrder,
      arrows: List<CardArrow>.unmodifiable(arrows),
      boardId: boardId,
      createdAt: createdAt,
      deletedAt: deletedAt,
    );
  }

  static String _trimCr(String line) =>
      line.endsWith('\r') ? line.substring(0, line.length - 1) : line;
}
