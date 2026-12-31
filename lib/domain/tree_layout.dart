import 'dart:ui';

import 'card.dart';

class TreeLayout {
  const TreeLayout({
    required this.rects,
    required this.childrenByParent,
    required this.roots,
    this.childIndent = 64,
    this.trunkOffset = 28,
    this.siblingGap = 22,
    this.childGap = 32,
  });

  static const TreeLayout empty = TreeLayout(
    rects: {},
    childrenByParent: {},
    roots: {},
  );

  final Map<String, Rect> rects;
  final Map<String, List<String>> childrenByParent;
  final Set<String> roots;
  final double childIndent;
  final double trunkOffset;
  final double siblingGap;
  final double childGap;

  Rect? rectOf(String id) => rects[id];

  List<String> childrenOf(String id) => childrenByParent[id] ?? const [];

  Set<String> subtreeIdsOf(String id) {
    if (!rects.containsKey(id)) {
      return const <String>{};
    }
    final ids = <String>{};
    final pending = <String>[id];
    while (pending.isNotEmpty) {
      final current = pending.removeLast();
      if (!ids.add(current)) {
        continue;
      }
      pending.addAll(childrenByParent[current] ?? const <String>[]);
    }
    return ids;
  }

  TreeLayout translatedSubtree(String id, Offset delta) {
    if (delta == Offset.zero || !rects.containsKey(id)) {
      return this;
    }
    final subtreeIds = subtreeIdsOf(id);
    final translatedRects = Map<String, Rect>.of(rects);
    for (final cardId in subtreeIds) {
      final rect = translatedRects[cardId];
      if (rect != null) {
        translatedRects[cardId] = rect.shift(delta);
      }
    }
    return TreeLayout(
      rects: translatedRects,
      childrenByParent: childrenByParent,
      roots: roots,
      childIndent: childIndent,
      trunkOffset: trunkOffset,
      siblingGap: siblingGap,
      childGap: childGap,
    );
  }
}

class TreeLayoutEngine {
  const TreeLayoutEngine._();

  static TreeLayout compute({
    required List<Card> cards,
    required Map<String, Size> sizes,
    double gridSpacing = 28,
    bool snapRoots = true,
    double childIndent = 64,
    double trunkOffset = 28,
    double siblingGap = 22,
    double childGap = 32,
  }) {
    final active = <String, Card>{
      for (final card in cards)
        if (!card.isDeleted && card.placement == CardPlacement.board)
          card.id: card,
    };
    if (active.isEmpty) {
      return TreeLayout.empty;
    }

    final parentOf = <String, String>{};
    final ids = active.keys.toList()..sort();
    for (final id in ids) {
      final candidate = active[id]!.parentId;
      if (candidate == null ||
          candidate == id ||
          !active.containsKey(candidate)) {
        continue;
      }
      if (_wouldCreateCycle(id, candidate, parentOf)) {
        continue;
      }
      parentOf[id] = candidate;
    }

    final children = <String, List<String>>{};
    for (final entry in parentOf.entries) {
      children.putIfAbsent(entry.value, () => []).add(entry.key);
    }
    int compareSiblings(String leftId, String rightId) {
      final left = active[leftId]!;
      final right = active[rightId]!;
      final byOrder = left.siblingOrder.compareTo(right.siblingOrder);
      if (byOrder != 0) {
        return byOrder;
      }
      final byTime = left.createdAt.compareTo(right.createdAt);
      if (byTime != 0) {
        return byTime;
      }
      return left.id.compareTo(right.id);
    }

    for (final list in children.values) {
      list.sort(compareSiblings);
    }

    final roots = active.keys.where((id) => !parentOf.containsKey(id)).toSet();
    final sortedRoots = roots.toList()..sort(compareSiblings);
    final rects = <String, Rect>{};

    double layoutSubtree(String id, Offset position) {
      final size = sizes[id] ?? const Size(220, 64);
      final rect = position & size;
      rects[id] = rect;
      var bottom = rect.bottom;
      final childIds = children[id] ?? const <String>[];
      if (childIds.isNotEmpty) {
        final childX = position.dx + childIndent;
        var childY = rect.bottom + childGap;
        for (final childId in childIds) {
          final childBottom = layoutSubtree(childId, Offset(childX, childY));
          bottom = childBottom;
          childY = childBottom + siblingGap;
        }
      }
      return bottom;
    }

    for (final rootId in sortedRoots) {
      final root = active[rootId]!;
      final rootPosition = snapRoots
          ? Offset(_snap(root.x, gridSpacing), _snap(root.y, gridSpacing))
          : Offset(root.x, root.y);
      layoutSubtree(rootId, rootPosition);
    }

    return TreeLayout(
      rects: rects,
      childrenByParent: {
        for (final entry in children.entries)
          entry.key: List<String>.unmodifiable(entry.value),
      },
      roots: Set<String>.unmodifiable(roots),
      childIndent: childIndent,
      trunkOffset: trunkOffset,
      siblingGap: siblingGap,
      childGap: childGap,
    );
  }

  static bool _wouldCreateCycle(
    String childId,
    String parentId,
    Map<String, String> parentOf,
  ) {
    String? current = parentId;
    final visited = <String>{};
    while (current != null) {
      if (current == childId) {
        return true;
      }
      if (!visited.add(current)) {
        return true;
      }
      current = parentOf[current];
    }
    return false;
  }

  static double _snap(double value, double spacing) {
    if (spacing <= 0) {
      return value;
    }
    return (value / spacing).round() * spacing;
  }
}

Offset arrowAnchorOnSide(Rect rect, ArrowSide side) {
  return switch (side) {
    ArrowSide.top => rect.topCenter,
    ArrowSide.right => rect.centerRight,
    ArrowSide.bottom => rect.bottomCenter,
    ArrowSide.left => rect.centerLeft,
  };
}
