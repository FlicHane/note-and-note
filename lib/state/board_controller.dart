import 'dart:collection';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../data/card_repository.dart';
import '../domain/board.dart';
import '../domain/card.dart';

typedef IdGenerator = String Function();

class BoardController extends ChangeNotifier {
  BoardController({
    required this.repository,
    IdGenerator? idGenerator,
    DateTime Function()? now,
  }) : _idGenerator = idGenerator ?? (() => const Uuid().v4()),
       _now = now ?? DateTime.now;

  final CardRepository repository;
  final IdGenerator _idGenerator;
  final DateTime Function() _now;

  final Map<String, Card> _cards = {};
  final Map<String, Board> _boards = {};
  final Set<String> _drafts = {};
  String _currentBoardId = defaultBoardId;
  var _loading = false;
  String? _loadError;

  bool get isLoading => _loading;
  String? get loadError => _loadError;
  bool get isLoaded => !_loading && _loadError == null;

  UnmodifiableListView<Card> get cards =>
      UnmodifiableListView(_cards.values.toList(growable: false));

  List<Board> get boards {
    final result = _boards.values.toList()
      ..sort((a, b) {
        final byTime = a.createdAt.compareTo(b.createdAt);
        return byTime != 0 ? byTime : a.id.compareTo(b.id);
      });
    return result;
  }

  String get currentBoardId {
    if (_boards.containsKey(_currentBoardId)) {
      return _currentBoardId;
    }
    if (_boards.containsKey(defaultBoardId)) {
      return defaultBoardId;
    }
    if (_boards.isNotEmpty) {
      return boards.first.id;
    }
    return defaultBoardId;
  }

  Board? get currentBoard => _boards[currentBoardId];

  List<Card> get trayCards {
    final result =
        _cards.values
            .where(
              (card) => !card.isDeleted && card.placement == CardPlacement.tray,
            )
            .toList()
          ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return result;
  }

  List<Card> get boardCards {
    final result = _cards.values
        .where(
          (card) =>
              !card.isDeleted &&
              card.placement == CardPlacement.board &&
              card.boardId == currentBoardId,
        )
        .toList();
    return result;
  }

  List<Card> get trashedCards {
    final result = _cards.values.where((card) => card.isDeleted).toList()
      ..sort((a, b) => b.deletedAt!.compareTo(a.deletedAt!));
    return result;
  }

  bool isDraft(String id) => _drafts.contains(id);

  Card? byId(String id) => _cards[id];

  Card? activeParentOf(Card card) {
    final parentId = card.parentId;
    if (parentId == null || parentId == card.id) {
      return null;
    }
    final parent = _cards[parentId];
    if (parent == null ||
        parent.isDeleted ||
        parent.placement != CardPlacement.board ||
        parent.boardId != card.boardId) {
      return null;
    }
    return parent;
  }

  bool isTopLevel(Card card) => activeParentOf(card) == null;

  bool hasChildren(Card card) => activeChildrenOf(card.id).isNotEmpty;

  List<Card> activeChildrenOf(String parentId) {
    final parent = _cards[parentId];
    if (parent == null ||
        parent.isDeleted ||
        parent.placement != CardPlacement.board) {
      return const [];
    }
    final children =
        _cards.values
            .where(
              (card) =>
                  !card.isDeleted &&
                  card.placement == CardPlacement.board &&
                  card.boardId == parent.boardId &&
                  card.parentId == parentId,
            )
            .toList()
          ..sort((a, b) {
            final byOrder = a.siblingOrder.compareTo(b.siblingOrder);
            if (byOrder != 0) {
              return byOrder;
            }
            final byTime = a.createdAt.compareTo(b.createdAt);
            if (byTime != 0) {
              return byTime;
            }
            return a.id.compareTo(b.id);
          });
    return children;
  }

  bool canMount(String childId, String parentId) {
    if (childId == parentId) {
      return false;
    }
    final child = _cards[childId];
    final parent = _cards[parentId];
    if (child == null ||
        parent == null ||
        child.isDeleted ||
        parent.isDeleted ||
        child.placement != CardPlacement.board ||
        parent.placement != CardPlacement.board ||
        child.boardId != parent.boardId) {
      return false;
    }
    var current = activeParentOf(parent);
    final visited = <String>{};
    while (current != null) {
      if (current.id == childId) {
        return false;
      }
      if (!visited.add(current.id)) {
        break;
      }
      current = activeParentOf(current);
    }
    return true;
  }

  Future<void> load() async {
    _loading = true;
    _loadError = null;
    notifyListeners();
    try {
      final loaded = repository.loadAll();
      final loadedBoards = repository.loadBoards();
      _boards
        ..clear()
        ..addEntries(loadedBoards.map((board) => MapEntry(board.id, board)));
      if (_boards.isEmpty) {
        final fallback = Board(
          id: defaultBoardId,
          name: defaultBoardName,
          createdAt: DateTime.utc(2026, 1, 1),
        );
        _boards[fallback.id] = fallback;
        await repository.saveBoard(fallback);
      }
      if (!_boards.containsKey(_currentBoardId)) {
        _currentBoardId = _boards.containsKey(defaultBoardId)
            ? defaultBoardId
            : _boards.keys.first;
      }
      _cards
        ..clear()
        ..addEntries(loaded.map((card) => MapEntry(card.id, card)));
      _drafts.clear();
    } on Object catch (error) {
      _loadError = '$error';
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<Card> createCard({
    required String text,
    required CardPlacement placement,
    double x = 0,
    double y = 0,
    CardKind kind = CardKind.plain,
  }) async {
    if (text.trim().isEmpty) {
      throw ArgumentError.value(text, 'text', '卡片文字不能为空');
    }
    final card = Card(
      id: _idGenerator(),
      text: text,
      done: false,
      kind: kind,
      placement: placement,
      x: x,
      y: y,
      boardId: currentBoardId,
      createdAt: _now(),
    );
    _cards[card.id] = card;
    notifyListeners();
    await repository.save(card);
    return card;
  }

  Card createBoardDraft({required double x, required double y}) {
    final card = Card(
      id: _idGenerator(),
      text: '',
      done: false,
      kind: CardKind.plain,
      placement: CardPlacement.board,
      x: x,
      y: y,
      boardId: currentBoardId,
      createdAt: _now(),
    );
    _cards[card.id] = card;
    _drafts.add(card.id);
    notifyListeners();
    return card;
  }

  Future<void> commitText(String id, String text) async {
    final card = _cards[id];
    if (card == null) {
      return;
    }
    if (_drafts.contains(id) && text.trim().isEmpty) {
      await discardDraft(id);
      return;
    }
    final updated = card.copyWith(text: text);
    _cards[id] = updated;
    _drafts.remove(id);
    if (!updated.isDeleted) {
      notifyListeners();
      await repository.save(updated);
    }
  }

  Future<void> discardDraft(String id) async {
    if (!_drafts.remove(id)) {
      return;
    }
    if (_cards.remove(id) != null) {
      notifyListeners();
    }
    await repository.permanentDelete(id);
  }

  Future<void> toggleDone(String id) async {
    final card = _cards[id];
    if (card == null || card.isDeleted) {
      return;
    }
    await _replace(card.copyWith(done: !card.done));
  }

  Future<void> moveCard(String id, double x, double y) async {
    final card = _cards[id];
    if (card == null || card.isDeleted) {
      return;
    }
    if (activeParentOf(card) != null) {
      return;
    }
    await _replace(card.copyWith(x: x, y: y));
  }

  Future<void> moveToBoard(String id, double x, double y) async {
    final card = _cards[id];
    if (card == null || card.isDeleted) {
      return;
    }
    await _replace(
      card.copyWith(
        placement: CardPlacement.board,
        boardId: currentBoardId,
        x: x,
        y: y,
        parentId: null,
      ),
    );
  }

  Future<void> mountCard(String childId, String parentId) async {
    if (!canMount(childId, parentId)) {
      return;
    }
    final child = _cards[childId]!;
    if (child.parentId == parentId) {
      return;
    }
    final siblings = activeChildrenOf(parentId);
    final nextOrder = siblings.isEmpty
        ? 0
        : siblings
                  .map((card) => card.siblingOrder)
                  .reduce((a, b) => a > b ? a : b) +
              1;
    await _replace(child.copyWith(parentId: parentId, siblingOrder: nextOrder));
  }

  Future<void> detachCard(String id, double x, double y) async {
    final card = _cards[id];
    if (card == null || card.isDeleted) {
      return;
    }
    await _replace(card.copyWith(parentId: null, siblingOrder: 0, x: x, y: y));
  }

  Future<void> reorderChild(String childId, int newIndex) async {
    final child = _cards[childId];
    final parent = child == null ? null : activeParentOf(child);
    if (child == null || parent == null) {
      return;
    }
    final siblings = activeChildrenOf(parent.id);
    final currentIndex = siblings.indexWhere((card) => card.id == childId);
    if (currentIndex < 0) {
      return;
    }
    final moved = siblings.removeAt(currentIndex);
    final boundedIndex = newIndex.clamp(0, siblings.length).toInt();
    siblings.insert(boundedIndex, moved);
    final updated = <Card>[];
    for (var index = 0; index < siblings.length; index++) {
      final card = siblings[index];
      if (card.siblingOrder != index) {
        final next = card.copyWith(siblingOrder: index);
        _cards[card.id] = next;
        updated.add(next);
      }
    }
    if (updated.isEmpty) {
      return;
    }
    notifyListeners();
    for (final card in updated) {
      await repository.save(card);
    }
  }

  Future<void> addArrow(
    String sourceId,
    String targetId, {
    required ArrowSide sourceSide,
  }) async {
    if (sourceId == targetId) {
      return;
    }
    final source = _cards[sourceId];
    final target = _cards[targetId];
    if (source == null ||
        target == null ||
        source.isDeleted ||
        target.isDeleted ||
        source.placement != CardPlacement.board ||
        target.placement != CardPlacement.board ||
        source.boardId != target.boardId ||
        source.arrows.any((arrow) => arrow.targetId == targetId)) {
      return;
    }
    final arrows = List<CardArrow>.unmodifiable([
      ...source.arrows,
      CardArrow(targetId: targetId, sourceSide: sourceSide),
    ]);
    await _replace(source.copyWith(arrows: arrows));
  }

  Future<void> removeArrow(String sourceId, String targetId) async {
    final source = _cards[sourceId];
    if (source == null ||
        !source.arrows.any((arrow) => arrow.targetId == targetId)) {
      return;
    }
    final arrows = List<CardArrow>.unmodifiable(
      source.arrows.where((arrow) => arrow.targetId != targetId),
    );
    await _replace(source.copyWith(arrows: arrows));
  }

  Future<void> resizeCard(String id, {double? width, double? height}) async {
    final card = _cards[id];
    if (card == null || card.isDeleted) {
      return;
    }
    await _replace(card.copyWith(width: width, height: height));
  }

  Future<void> fitCardToText(String id) async {
    final card = _cards[id];
    if (card == null || card.isDeleted) {
      return;
    }
    if (card.width == null && card.height == null) {
      return;
    }
    await _replace(card.withAutoSize());
  }

  Future<void> setCardKind(String id, CardKind kind) async {
    final card = _cards[id];
    if (card == null || card.isDeleted || card.kind == kind) {
      return;
    }
    await _replace(
      card.copyWith(
        kind: kind,
        done: kind == CardKind.todo ? card.done : false,
      ),
    );
  }

  Future<void> deleteCard(
    String id, {
    Map<String, Offset>? currentPositions,
  }) async {
    final card = _cards[id];
    if (card == null || card.isDeleted) {
      return;
    }
    final children = activeChildrenOf(id);
    final changed = <Card>[card.copyWith(deletedAt: _now())];
    _cards[id] = changed.first;
    for (final child in children) {
      final position = currentPositions?[child.id];
      if (position != null) {
        final moved = child.copyWith(x: position.dx, y: position.dy);
        _cards[child.id] = moved;
        changed.add(moved);
      }
    }
    notifyListeners();
    for (final updated in changed) {
      await repository.save(updated);
    }
  }

  Future<void> restoreCard(String id) async {
    final card = _cards[id];
    if (card == null || !card.isDeleted) {
      return;
    }
    await _replace(card.copyWith(deletedAt: null));
  }

  Future<void> emptyTrash() async {
    final ids = _cards.values
        .where((card) => card.isDeleted)
        .map((card) => card.id)
        .toList();
    if (ids.isEmpty) {
      return;
    }
    for (final id in ids) {
      _cards.remove(id);
      _drafts.remove(id);
    }
    final trashIds = ids.toSet();
    final cleaned = <Card>[];
    for (final entry in _cards.entries.toList()) {
      final card = entry.value;
      final arrows = card.arrows
          .where((arrow) => !trashIds.contains(arrow.targetId))
          .toList(growable: false);
      final parentGone =
          card.parentId != null && trashIds.contains(card.parentId);
      if (parentGone || arrows.length != card.arrows.length) {
        final updated = card.copyWith(
          parentId: parentGone ? null : card.parentId,
          arrows: List<CardArrow>.unmodifiable(arrows),
        );
        _cards[card.id] = updated;
        cleaned.add(updated);
      }
    }
    notifyListeners();
    for (final id in ids) {
      await repository.permanentDelete(id);
    }
    for (final card in cleaned) {
      await repository.save(card);
    }
  }

  List<Card> searchBoard(String query) {
    final needle = query.trim().toLowerCase();
    if (needle.isEmpty) {
      return const [];
    }
    return _cards.values
        .where(
          (card) =>
              !card.isDeleted &&
              card.placement == CardPlacement.board &&
              card.boardId == currentBoardId &&
              card.text.toLowerCase().contains(needle),
        )
        .toList();
  }

  Future<Board> createBoard(String name) async {
    final trimmed = name.replaceAll(RegExp(r'[\r\n]+'), ' ').trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(name, 'name', '板子名称不能为空');
    }
    final board = Board(id: _idGenerator(), name: trimmed, createdAt: _now());
    _boards[board.id] = board;
    _currentBoardId = board.id;
    notifyListeners();
    await repository.saveBoard(board);
    return board;
  }

  Future<void> renameBoard(String id, String name) async {
    final board = _boards[id];
    final trimmed = name.replaceAll(RegExp(r'[\r\n]+'), ' ').trim();
    if (board == null || trimmed.isEmpty || board.name == trimmed) {
      return;
    }
    final updated = board.copyWith(name: trimmed);
    _boards[id] = updated;
    notifyListeners();
    await repository.saveBoard(updated);
  }

  void selectBoard(String id) {
    if (!_boards.containsKey(id) || _currentBoardId == id) {
      return;
    }
    _currentBoardId = id;
    notifyListeners();
  }

  Future<void> _replace(Card updated) async {
    _cards[updated.id] = updated;
    notifyListeners();
    await repository.save(updated);
  }
}
