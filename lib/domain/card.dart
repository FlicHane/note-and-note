import 'board.dart';

enum CardPlacement {
  tray,
  board;

  String get wireName => name;

  static CardPlacement parse(String value) => switch (value) {
    'tray' => CardPlacement.tray,
    'board' => CardPlacement.board,
    _ => throw FormatException('未知的卡片位置: $value'),
  };
}

enum CardKind {
  todo,
  plain;

  String get wireName => name;

  static CardKind parse(String value) => switch (value) {
    'todo' => CardKind.todo,
    'plain' => CardKind.plain,
    _ => throw FormatException('未知的卡片类型: $value'),
  };
}

enum ArrowSide {
  top,
  right,
  bottom,
  left;

  String get wireName => name;

  static ArrowSide parse(String value) => switch (value) {
    'top' => ArrowSide.top,
    'right' => ArrowSide.right,
    'bottom' => ArrowSide.bottom,
    'left' => ArrowSide.left,
    _ => throw FormatException('未知的箭头连接边: $value'),
  };
}

class CardArrow {
  const CardArrow({required this.targetId, required this.sourceSide});

  final String targetId;
  final ArrowSide sourceSide;

  @override
  bool operator ==(Object other) =>
      other is CardArrow &&
      other.targetId == targetId &&
      other.sourceSide == sourceSide;

  @override
  int get hashCode => Object.hash(targetId, sourceSide);
}

const Object _unsetDeletedAt = Object();
const Object _unsetParentId = Object();

class Card {
  const Card({
    required this.id,
    required this.text,
    required this.done,
    required this.placement,
    required this.x,
    required this.y,
    required this.createdAt,
    this.deletedAt,
    this.kind = CardKind.todo,
    this.width,
    this.height,
    this.parentId,
    this.siblingOrder = 0,
    this.arrows = const [],
    this.boardId = defaultBoardId,
  });

  final String id;
  final String text;
  final bool done;
  final CardKind kind;
  final CardPlacement placement;
  final double x;
  final double y;
  final double? width;
  final double? height;
  final String? parentId;
  final int siblingOrder;
  final List<CardArrow> arrows;
  final String boardId;
  final DateTime createdAt;
  final DateTime? deletedAt;

  bool get isDeleted => deletedAt != null;

  Card copyWith({
    String? text,
    bool? done,
    CardKind? kind,
    CardPlacement? placement,
    double? x,
    double? y,
    double? width,
    double? height,
    Object? parentId = _unsetParentId,
    int? siblingOrder,
    List<CardArrow>? arrows,
    String? boardId,
    DateTime? createdAt,
    Object? deletedAt = _unsetDeletedAt,
  }) {
    return Card(
      id: id,
      text: text ?? this.text,
      done: done ?? this.done,
      kind: kind ?? this.kind,
      placement: placement ?? this.placement,
      x: x ?? this.x,
      y: y ?? this.y,
      width: width ?? this.width,
      height: height ?? this.height,
      parentId: identical(parentId, _unsetParentId)
          ? this.parentId
          : parentId as String?,
      siblingOrder: siblingOrder ?? this.siblingOrder,
      arrows: arrows == null
          ? this.arrows
          : List<CardArrow>.unmodifiable(arrows),
      boardId: boardId ?? this.boardId,
      createdAt: createdAt ?? this.createdAt,
      deletedAt: identical(deletedAt, _unsetDeletedAt)
          ? this.deletedAt
          : deletedAt as DateTime?,
    );
  }

  Card withAutoSize() {
    return Card(
      id: id,
      text: text,
      done: done,
      kind: kind,
      placement: placement,
      x: x,
      y: y,
      parentId: parentId,
      siblingOrder: siblingOrder,
      arrows: arrows,
      boardId: boardId,
      createdAt: createdAt,
      deletedAt: deletedAt,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is Card &&
      other.id == id &&
      other.text == text &&
      other.done == done &&
      other.kind == kind &&
      other.placement == placement &&
      other.x == x &&
      other.y == y &&
      other.width == width &&
      other.height == height &&
      other.parentId == parentId &&
      other.siblingOrder == siblingOrder &&
      _sameArrows(other.arrows, arrows) &&
      other.boardId == boardId &&
      other.createdAt == createdAt &&
      other.deletedAt == deletedAt;

  @override
  int get hashCode => Object.hash(
    id,
    text,
    done,
    kind,
    placement,
    x,
    y,
    width,
    height,
    parentId,
    siblingOrder,
    Object.hashAll(arrows),
    boardId,
    createdAt,
    deletedAt,
  );

  static bool _sameArrows(List<CardArrow> a, List<CardArrow> b) {
    if (a.length != b.length) {
      return false;
    }
    for (var index = 0; index < a.length; index++) {
      if (a[index] != b[index]) {
        return false;
      }
    }
    return true;
  }
}
