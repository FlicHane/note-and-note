import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';

import '../data/secret_store.dart';
import '../data/sync_config_store.dart';
import '../data/viewport_state_store.dart';
import '../domain/board.dart';
import '../domain/card.dart';
import '../domain/tree_layout.dart';
import '../state/board_controller.dart';
import '../state/font_settings_controller.dart';
import '../state/sync_controller.dart';
import '../state/widget_mode_controller.dart';
import 'app_palette.dart';
import 'board_alignment.dart';
import 'board_menu.dart';
import 'board_viewport.dart';
import 'board_relations_painter.dart';
import 'card_widget.dart';
import 'conflict_dialog.dart';
import 'fluent/fluent_button.dart';
import 'fluent/fluent_flyout.dart';
import 'fluent/fluent_tokens.dart';
import 'font_settings_page.dart';
import 'inline_search.dart';
import 'merge_conflict_page.dart';
import 'quick_capture_sheet.dart';
import 'sync_settings_page.dart';
import 'sync_status.dart';
import 'trash_page.dart';
import 'tray_panel.dart';
import 'widget_mode_settings_page.dart';
import 'widget_mode_toolbar.dart';

class BoardPage extends StatefulWidget {
  const BoardPage({
    super.key,
    required this.boardController,
    required this.syncController,
    required this.configStore,
    required this.secretStore,
    this.fontSettingsController,
    this.viewportStateStore,
    this.widgetModeController,
    this.initialViewport = const BoardViewportState(),
  });

  final BoardController boardController;
  final SyncController syncController;
  final SyncConfigStore configStore;
  final SecretStore secretStore;
  final FontSettingsController? fontSettingsController;
  final ViewportStateStore? viewportStateStore;
  final WidgetModeController? widgetModeController;
  final BoardViewportState initialViewport;

  @override
  State<BoardPage> createState() => _BoardPageState();
}

class _BoardPageState extends State<BoardPage> {
  late final BoardViewportController _viewport;
  late String _viewportBoardId;
  final FocusNode _boardFocusNode = FocusNode(debugLabel: 'board');
  final GlobalKey _boardStackKey = GlobalKey();
  final GlobalKey _boardButtonKey = GlobalKey();
  final Map<String, GlobalKey> _cardKeys = {};
  final Map<String, Size> _cardSizes = {};
  final Set<String> _editingCardIds = {};

  String? _draggingCardId;
  Offset _dragPreviewDelta = Offset.zero;
  BoardAlignment? _dragAlignment;
  String? _mountDropTargetId;
  String? _highlightedCardId;
  final Set<String> _selectedCardIds = {};
  String? _selectedSortCardId;
  ArrowRef? _selectedArrow;
  ArrowRef? _hoveredArrow;
  String? _arrowDragSourceId;
  ArrowSide? _arrowDragSide;
  Offset? _arrowDragPointerWorld;
  String? _reorderChildId;
  int? _reorderTargetIndex;
  Timer? _highlightTimer;
  Timer? _viewportSaveTimer;
  int? _blankTapPointer;
  Offset? _blankTapDown;
  bool _blankTapMoved = false;
  int? _marqueePointer;
  Offset? _marqueeStart;
  Rect? _marqueeRect;
  bool _gestureSuppressed = false;
  Duration? _lastBlankTapTime;
  Offset? _lastBlankTapPosition;
  Offset _gestureFocalPoint = Offset.zero;
  double _gestureScale = 1;
  bool _handlingConflict = false;
  bool _conflictCheckScheduled = false;
  bool _searchOpen = false;

  @override
  void initState() {
    super.initState();
    _viewport = BoardViewportController(
      initialScale: widget.initialViewport.scale,
      initialOffset: Offset(
        widget.initialViewport.offsetX,
        widget.initialViewport.offsetY,
      ),
    );
    _viewportBoardId = widget.boardController.currentBoardId;
    widget.boardController.addListener(_handleBoardChanged);
    widget.syncController.addListener(_handleSyncChanged);
    _viewport.addListener(_handleViewportChanged);
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _scheduleConflictCheck(),
    );
  }

  @override
  void dispose() {
    widget.boardController.removeListener(_handleBoardChanged);
    widget.syncController.removeListener(_handleSyncChanged);
    _viewportSaveTimer?.cancel();
    _saveViewportNow();
    _viewport
      ..removeListener(_handleViewportChanged)
      ..dispose();
    _boardFocusNode.dispose();
    _highlightTimer?.cancel();
    super.dispose();
  }

  void _handleBoardChanged() {
    if (!mounted) {
      return;
    }
    final boardId = widget.boardController.currentBoardId;
    if (boardId != _viewportBoardId) {
      _viewportSaveTimer?.cancel();
      _saveViewportNow();
      _viewportBoardId = boardId;
      final saved =
          widget.viewportStateStore?.load(boardId) ??
          const BoardViewportState();
      widget.viewportStateStore?.saveLastBoardId(boardId);
      _viewport.jumpTo(
        scale: saved.scale,
        offset: Offset(saved.offsetX, saved.offsetY),
      );
      _resetBoardInteraction();
    }
    _editingCardIds.removeWhere(
      (id) => widget.boardController.byId(id) == null,
    );
    _cardSizes.removeWhere((id, _) => widget.boardController.byId(id) == null);
    _selectedCardIds.removeWhere((id) {
      final card = widget.boardController.byId(id);
      return card == null ||
          card.isDeleted ||
          card.placement != CardPlacement.board;
    });
    final selectedSortCardId = _selectedSortCardId;
    if (selectedSortCardId != null) {
      final card = widget.boardController.byId(selectedSortCardId);
      if (card == null ||
          card.isDeleted ||
          card.placement != CardPlacement.board ||
          widget.boardController.activeParentOf(card) == null) {
        _selectedSortCardId = null;
      }
    }
    final selected = _selectedArrow;
    if (selected != null &&
        !_arrowExists(selected.sourceId, selected.targetId)) {
      _selectedArrow = null;
    }
    final hovered = _hoveredArrow;
    if (hovered != null && !_arrowExists(hovered.sourceId, hovered.targetId)) {
      _hoveredArrow = null;
    }
    setState(() {});
  }

  void _resetBoardInteraction() {
    _editingCardIds.clear();
    _selectedCardIds.clear();
    _selectedSortCardId = null;
    _selectedArrow = null;
    _hoveredArrow = null;
    _draggingCardId = null;
    _dragPreviewDelta = Offset.zero;
    _dragAlignment = null;
    _mountDropTargetId = null;
    _highlightedCardId = null;
    _arrowDragSourceId = null;
    _arrowDragSide = null;
    _arrowDragPointerWorld = null;
    _reorderChildId = null;
    _reorderTargetIndex = null;
    _blankTapPointer = null;
    _blankTapDown = null;
    _blankTapMoved = false;
    _lastBlankTapTime = null;
    _lastBlankTapPosition = null;
    _marqueePointer = null;
    _marqueeStart = null;
    _marqueeRect = null;
    _searchOpen = false;
  }

  bool _arrowExists(String sourceId, String targetId) {
    final source = widget.boardController.byId(sourceId);
    final target = widget.boardController.byId(targetId);
    return source != null &&
        target != null &&
        !source.isDeleted &&
        !target.isDeleted &&
        source.placement == CardPlacement.board &&
        target.placement == CardPlacement.board &&
        source.arrows.any((arrow) => arrow.targetId == targetId);
  }

  TreeLayout _baseLayout() {
    return TreeLayoutEngine.compute(
      cards: widget.boardController.boardCards,
      sizes: _cardSizes,
      snapRoots: false,
    );
  }

  TreeLayout _computeLayout() {
    final layout = _baseLayout();
    final draggingId = _draggingCardId;
    if (draggingId != null && _dragPreviewDelta != Offset.zero) {
      return layout.translatedSubtree(draggingId, _dragPreviewDelta);
    }
    return layout;
  }

  Rect? _visibleWorldRect() {
    final size = _viewport.viewportSize;
    if (size.isEmpty) {
      return null;
    }
    return Rect.fromPoints(
      _viewport.toWorld(Offset.zero),
      _viewport.toWorld(Offset(size.width, size.height)),
    );
  }

  BoardAlignment _alignmentForRect(
    String draggedId,
    Rect movedRect, {
    TreeLayout? baseLayout,
  }) {
    final layout = baseLayout ?? _baseLayout();
    if (!layout.rects.containsKey(draggedId)) {
      return BoardAlignment.none;
    }
    final subtreeIds = layout.subtreeIdsOf(draggedId);
    final visible = _visibleWorldRect();
    final others = <Rect>[];
    for (final entry in layout.rects.entries) {
      if (subtreeIds.contains(entry.key)) {
        continue;
      }
      final rect = entry.value;
      if (visible != null && !rect.overlaps(visible.inflate(1))) {
        continue;
      }
      others.add(rect);
    }
    if (others.isEmpty) {
      return BoardAlignment.none;
    }
    final scale = _viewport.scale;
    return BoardAlignment.compute(
      dragged: movedRect,
      others: others,
      threshold: 12 / scale,
      guidePadding: 8 / scale,
    );
  }

  void _handleViewportChanged() {
    if (mounted) {
      setState(() {});
    }
    _scheduleViewportSave();
  }

  void _scheduleViewportSave() {
    if (widget.viewportStateStore == null) {
      return;
    }
    _viewportSaveTimer?.cancel();
    _viewportSaveTimer = Timer(
      const Duration(milliseconds: 350),
      _saveViewportNow,
    );
  }

  void _saveViewportNow() {
    final store = widget.viewportStateStore;
    if (store == null) {
      return;
    }
    final offset = _viewport.offset;
    store.save(
      BoardViewportState(
        offsetX: offset.dx,
        offsetY: offset.dy,
        scale: _viewport.scale,
      ),
      _viewportBoardId,
    );
  }

  void _handleSyncChanged() {
    if (widget.syncController.phase == SyncPhase.conflict) {
      _scheduleConflictCheck();
    }
  }

  void _scheduleConflictCheck() {
    if (_conflictCheckScheduled || !mounted) {
      return;
    }
    _conflictCheckScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _conflictCheckScheduled = false;
      if (!mounted ||
          _handlingConflict ||
          widget.syncController.phase != SyncPhase.conflict ||
          widget.syncController.activeConflict == null) {
        return;
      }
      final route = ModalRoute.of(context);
      if (route != null && !route.isCurrent) {
        return;
      }
      unawaited(_presentConflicts());
    });
  }

  Future<void> _presentConflicts() async {
    if (_handlingConflict || !mounted) {
      return;
    }
    _handlingConflict = true;
    try {
      while (mounted) {
        final conflict = widget.syncController.activeConflict;
        if (conflict == null ||
            widget.syncController.phase != SyncPhase.conflict) {
          break;
        }
        if (!mounted) {
          return;
        }
        final choice = await showConflictDialog(context, conflict);
        if (!mounted || choice == null) {
          break;
        }
        switch (choice) {
          case ConflictDialogChoice.keepLocal:
            await widget.syncController.keepLocalConflict();
          case ConflictDialogChoice.useRemote:
            await widget.syncController.useRemoteConflict();
          case ConflictDialogChoice.merge:
            final merged = await Navigator.of(context).push<String>(
              CupertinoPageRoute(
                builder: (_) => MergeConflictPage(conflict: conflict),
              ),
            );
            if (!mounted) {
              return;
            }
            if (merged != null) {
              await widget.syncController.resolveConflictWithText(merged);
            }
        }
      }
    } finally {
      _handlingConflict = false;
      if (mounted &&
          widget.syncController.phase == SyncPhase.conflict &&
          widget.syncController.activeConflict != null) {
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => _scheduleConflictCheck(),
        );
      }
    }
  }

  Future<void> _quickCapture() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final text = await showQuickCaptureSheet(context);
    if (!mounted || text == null) {
      return;
    }
    await widget.boardController.createCard(
      text: text,
      placement: CardPlacement.tray,
    );
    widget.syncController.onLocalChange();
    _scheduleConflictCheck();
  }

  void _toggleSearch() {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _searchOpen = !_searchOpen);
  }

  void _closeSearch() {
    if (_searchOpen && mounted) {
      setState(() => _searchOpen = false);
    }
  }

  void _selectSearchResult(String id) {
    final card = widget.boardController.byId(id);
    _closeSearch();
    if (card != null &&
        !card.isDeleted &&
        card.placement == CardPlacement.board) {
      final layout = _computeLayout();
      final rect = layout.rectOf(card.id);
      _viewport.centerOn(
        rect?.topLeft ?? Offset(card.x, card.y),
        cardSize: rect?.size ?? Size(card.width ?? 247, card.height ?? 96),
      );
      _highlightCard(id);
    }
    _scheduleConflictCheck();
  }

  Future<void> _openTrash() async {
    FocusManager.instance.primaryFocus?.unfocus();
    await Navigator.of(context).push<void>(
      CupertinoPageRoute(
        builder: (_) => TrashPage(
          boardController: widget.boardController,
          syncController: widget.syncController,
        ),
      ),
    );
    _scheduleConflictCheck();
  }

  Future<void> _openSyncSettings() async {
    FocusManager.instance.primaryFocus?.unfocus();
    await Navigator.of(context).push<void>(
      CupertinoPageRoute(
        builder: (_) => SyncSettingsPage(
          configStore: widget.configStore,
          secretStore: widget.secretStore,
          onSaved: () async {
            unawaited(widget.syncController.reloadConfiguration());
          },
        ),
      ),
    );
    _scheduleConflictCheck();
  }

  Future<void> _openFontSettings() async {
    final controller = widget.fontSettingsController;
    if (controller == null) {
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    await Navigator.of(context).push<void>(
      CupertinoPageRoute(
        builder: (_) => FontSettingsPage(controller: controller),
      ),
    );
    _scheduleConflictCheck();
  }

  void _highlightCard(String id) {
    _highlightTimer?.cancel();
    setState(() => _highlightedCardId = id);
    _highlightTimer = Timer(const Duration(milliseconds: 1800), () {
      if (mounted && _highlightedCardId == id) {
        setState(() => _highlightedCardId = null);
      }
    });
  }

  void _handleToggleDone(String id) {
    FocusManager.instance.primaryFocus?.unfocus();
    unawaited(_toggleDone(id));
  }

  Future<void> _toggleDone(String id) async {
    await widget.boardController.toggleDone(id);
    widget.syncController.onLocalChange();
  }

  void _handleDelete(String id) {
    FocusManager.instance.primaryFocus?.unfocus();
    unawaited(_deleteCard(id));
  }

  Future<void> _deleteCard(String id) async {
    final positions = <String, Offset>{
      for (final entry in _computeLayout().rects.entries)
        entry.key: entry.value.topLeft,
    };
    await widget.boardController.deleteCard(id, currentPositions: positions);
    widget.syncController.onLocalChange();
  }

  void _handleSetKind(String id, CardKind kind) {
    FocusManager.instance.primaryFocus?.unfocus();
    unawaited(_setKind(id, kind));
  }

  Future<void> _setKind(String id, CardKind kind) async {
    await widget.boardController.setCardKind(id, kind);
    if (widget.boardController.byId(id) != null) {
      widget.syncController.onLocalChange();
    }
  }

  void _handleResizeCard(String id, CardSizePatch patch) {
    unawaited(_resizeCard(id, patch));
  }

  Future<void> _resizeCard(String id, CardSizePatch patch) async {
    await widget.boardController.resizeCard(
      id,
      width: patch.width,
      height: patch.height,
    );
    if (widget.boardController.byId(id) != null) {
      widget.syncController.onLocalChange();
    }
  }

  void _handleFitCardToText(String id) {
    FocusManager.instance.primaryFocus?.unfocus();
    unawaited(_fitCardToText(id));
  }

  Future<void> _fitCardToText(String id) async {
    await widget.boardController.fitCardToText(id);
    if (widget.boardController.byId(id) != null) {
      widget.syncController.onLocalChange();
    }
  }

  void _handleCommitText(String id, String text) {
    unawaited(_commitText(id, text));
  }

  Future<void> _commitText(String id, String text) async {
    await widget.boardController.commitText(id, text);
    if (widget.boardController.byId(id) != null) {
      widget.syncController.onLocalChange();
    }
  }

  void _handleEditingChanged(String id, bool editing) {
    if (!mounted) {
      return;
    }
    setState(() {
      if (editing) {
        _editingCardIds.add(id);
      } else {
        _editingCardIds.remove(id);
      }
    });
  }

  Future<void> _moveBoardCard(String id, Offset world) async {
    await widget.boardController.moveCard(id, world.dx, world.dy);
    widget.syncController.onLocalChange();
  }

  void _handleCardDragStart(String id) {
    if (!mounted || _marqueePointer != null) {
      return;
    }
    final baseLayout = _baseLayout();
    final baseRect = baseLayout.rectOf(id);
    final alignment = baseRect == null
        ? null
        : _alignmentForRect(id, baseRect, baseLayout: baseLayout);
    setState(() {
      _draggingCardId = id;
      _dragPreviewDelta = Offset.zero;
      _dragAlignment = alignment;
      _mountDropTargetId = null;
      _selectedArrow = null;
      _selectedCardIds.clear();
      _selectedSortCardId = null;
    });
  }

  void _handleCardDragMove(
    String id,
    Offset globalPosition,
    Offset worldDelta,
  ) {
    if (_marqueePointer != null || _draggingCardId != id) {
      return;
    }
    final target = _boardCardAt(globalPosition, excludeId: id);
    final validTarget =
        target != null && widget.boardController.canMount(id, target)
        ? target
        : null;
    if (!mounted) {
      return;
    }
    if (validTarget != _mountDropTargetId || worldDelta != _dragPreviewDelta) {
      final baseLayout = _baseLayout();
      final baseRect = baseLayout.rectOf(id);
      final alignment = validTarget == null && baseRect != null
          ? _alignmentForRect(
              id,
              baseRect.shift(worldDelta),
              baseLayout: baseLayout,
            )
          : null;
      setState(() {
        _mountDropTargetId = validTarget;
        _dragPreviewDelta = worldDelta;
        _dragAlignment = alignment;
      });
    }
  }

  void _handleCardDrop(String id, Offset globalPosition, Offset droppedWorld) {
    if (_draggingCardId != id) {
      return;
    }
    final target = _boardCardAt(globalPosition, excludeId: id);
    final controller = widget.boardController;
    final card = controller.byId(id);
    if (mounted) {
      setState(() {
        _draggingCardId = null;
        _dragPreviewDelta = Offset.zero;
        _dragAlignment = null;
        _mountDropTargetId = null;
        _selectedArrow = null;
      });
    }
    if (target != null) {
      if (controller.canMount(id, target)) {
        unawaited(_mountCard(id, target));
      }
      return;
    }
    if (card == null) {
      return;
    }
    final baseLayout = _baseLayout();
    final baseRect = baseLayout.rectOf(id);
    final gridWorld = BoardGrid.snap(droppedWorld);
    var targetWorld = gridWorld;
    if (baseRect != null) {
      final movedRect = Rect.fromLTWH(
        droppedWorld.dx,
        droppedWorld.dy,
        baseRect.width,
        baseRect.height,
      );
      final alignment = _alignmentForRect(
        id,
        movedRect,
        baseLayout: baseLayout,
      );
      targetWorld = Offset(
        alignment.dx != null ? movedRect.left + alignment.dx! : gridWorld.dx,
        alignment.dy != null ? movedRect.top + alignment.dy! : gridWorld.dy,
      );
    }
    if (controller.activeParentOf(card) != null) {
      unawaited(_detachCard(id, targetWorld));
    } else {
      unawaited(_moveBoardCard(id, targetWorld));
    }
  }

  void _handleCardDragCancelled(String id) {
    if (!mounted || _draggingCardId != id) {
      return;
    }
    setState(() {
      _draggingCardId = null;
      _dragPreviewDelta = Offset.zero;
      _dragAlignment = null;
      _mountDropTargetId = null;
    });
  }

  Future<void> _mountCard(String childId, String parentId) async {
    await widget.boardController.mountCard(childId, parentId);
    widget.syncController.onLocalChange();
  }

  Future<void> _detachCard(String id, Offset world) async {
    await widget.boardController.detachCard(id, world.dx, world.dy);
    widget.syncController.onLocalChange();
  }

  void _handleCardSizeChanged(String id, Size size) {
    if (!mounted || _cardSizes[id] == size) {
      return;
    }
    setState(() => _cardSizes[id] = size);
  }

  Offset? _worldFromGlobal(Offset globalPosition) {
    final boardObject = _boardStackKey.currentContext?.findRenderObject();
    if (boardObject is! RenderBox) {
      return null;
    }
    return _viewport.toWorld(boardObject.globalToLocal(globalPosition));
  }

  void _handleArrowDragStart(
    String sourceId,
    ArrowSide side,
    Offset globalPosition,
  ) {
    _boardFocusNode.requestFocus();
    final world = _worldFromGlobal(globalPosition);
    setState(() {
      _arrowDragSourceId = sourceId;
      _arrowDragSide = side;
      _arrowDragPointerWorld = world;
      _selectedArrow = null;
      _selectedCardIds.clear();
      _selectedSortCardId = null;
      _hoveredArrow = null;
    });
  }

  void _handleArrowDragUpdate(Offset globalPosition) {
    if (_arrowDragSourceId == null) {
      return;
    }
    final world = _worldFromGlobal(globalPosition);
    if (world != null && mounted) {
      setState(() => _arrowDragPointerWorld = world);
    }
  }

  void _handleArrowDragEnd(Offset globalPosition) {
    final sourceId = _arrowDragSourceId;
    final side = _arrowDragSide;
    if (sourceId == null || side == null) {
      return;
    }
    final targetId = _boardCardAt(globalPosition, excludeId: sourceId);
    if (mounted) {
      setState(() {
        _arrowDragSourceId = null;
        _arrowDragSide = null;
        _arrowDragPointerWorld = null;
      });
    }
    if (targetId != null) {
      unawaited(_addArrow(sourceId, targetId, side));
    }
  }

  void _handleArrowDragCancel() {
    if (_arrowDragSourceId == null) {
      return;
    }
    setState(() {
      _arrowDragSourceId = null;
      _arrowDragSide = null;
      _arrowDragPointerWorld = null;
    });
  }

  Future<void> _addArrow(
    String sourceId,
    String targetId,
    ArrowSide side,
  ) async {
    await widget.boardController.addArrow(sourceId, targetId, sourceSide: side);
    widget.syncController.onLocalChange();
  }

  bool get _usesTouchCardSelection {
    final platform = defaultTargetPlatform;
    return platform == TargetPlatform.android || platform == TargetPlatform.iOS;
  }

  void _handleCardTap(String id) {
    if (!mounted) {
      return;
    }
    final card = widget.boardController.byId(id);
    final canSort =
        card != null &&
        !card.isDeleted &&
        card.placement == CardPlacement.board &&
        widget.boardController.activeParentOf(card) != null &&
        !_editingCardIds.contains(id);
    final next = canSort ? id : null;
    if (_selectedSortCardId == next &&
        _selectedArrow == null &&
        _selectedCardIds.isEmpty) {
      return;
    }
    setState(() {
      _selectedSortCardId = next;
      _selectedArrow = null;
      _selectedCardIds.clear();
    });
  }

  void _handleSortStart(String childId) {
    if (HardwareKeyboard.instance.isControlPressed) {
      return;
    }
    _boardFocusNode.requestFocus();
    setState(() {
      _reorderChildId = childId;
      _reorderTargetIndex = null;
      _selectedArrow = null;
    });
  }

  void _handleSortUpdate(String childId, Offset globalPosition) {
    final world = _worldFromGlobal(globalPosition);
    if (world == null) {
      return;
    }
    final card = widget.boardController.byId(childId);
    final parent = card == null
        ? null
        : widget.boardController.activeParentOf(card);
    if (parent == null) {
      return;
    }
    final siblings = widget.boardController
        .activeChildrenOf(parent.id)
        .where((item) => item.id != childId)
        .toList();
    final layout = _computeLayout();
    var index = siblings.length;
    for (var i = 0; i < siblings.length; i++) {
      final rect = layout.rectOf(siblings[i].id);
      if (rect != null && world.dy < rect.center.dy) {
        index = i;
        break;
      }
    }
    if (index != _reorderTargetIndex && mounted) {
      setState(() => _reorderTargetIndex = index);
    }
  }

  void _handleSortEnd(String childId) {
    final index = _reorderTargetIndex;
    if (mounted) {
      setState(() {
        _reorderChildId = null;
        _reorderTargetIndex = null;
      });
    }
    if (index != null) {
      unawaited(_reorderChild(childId, index));
    }
  }

  void _handleSortCancel() {
    if (_reorderChildId == null) {
      return;
    }
    setState(() {
      _reorderChildId = null;
      _reorderTargetIndex = null;
    });
  }

  Future<void> _reorderChild(String childId, int index) async {
    await widget.boardController.reorderChild(childId, index);
    widget.syncController.onLocalChange();
  }

  void _handlePointerHover(PointerHoverEvent event) {
    if (_draggingCardId != null ||
        _arrowDragSourceId != null ||
        _reorderChildId != null) {
      return;
    }
    final world = _viewport.toWorld(event.localPosition);
    final arrow = BoardRelationGeometry.arrowAt(
      layout: _computeLayout(),
      cards: widget.boardController.boardCards,
      worldPoint: world,
      tolerance: 8 / _viewport.scale,
    );
    if (arrow != _hoveredArrow && mounted) {
      setState(() => _hoveredArrow = arrow);
    }
  }

  void _handleBoardTap(TapUpDetails details) {
    final world = _viewport.toWorld(details.localPosition);
    final arrow = BoardRelationGeometry.arrowAt(
      layout: _computeLayout(),
      cards: widget.boardController.boardCards,
      worldPoint: world,
      tolerance: 8 / _viewport.scale,
    );
    if (arrow != null) {
      _boardFocusNode.requestFocus();
    }
    if (mounted &&
        (arrow != _selectedArrow ||
            (arrow != null && _selectedCardIds.isNotEmpty) ||
            (arrow == null && _selectedCardIds.isNotEmpty) ||
            _selectedSortCardId != null)) {
      setState(() {
        _selectedArrow = arrow;
        _selectedSortCardId = null;
        if (arrow != null || _selectedCardIds.isNotEmpty) {
          _selectedCardIds.clear();
        }
      });
    }
  }

  Future<void> _handleBoardSecondaryTap(TapUpDetails details) async {
    final world = _viewport.toWorld(details.localPosition);
    final arrow = BoardRelationGeometry.arrowAt(
      layout: _computeLayout(),
      cards: widget.boardController.boardCards,
      worldPoint: world,
      tolerance: 8 / _viewport.scale,
    );
    if (arrow == null) {
      return;
    }
    setState(() {
      _selectedArrow = arrow;
      _selectedCardIds.clear();
    });
    final overlay = Overlay.of(
      context,
      rootOverlay: true,
    ).context.findRenderObject();
    final overlayBox = overlay is RenderBox ? overlay : null;
    final global = details.globalPosition;
    final shouldDelete = await showGeneralDialog<bool>(
      context: context,
      barrierDismissible: true,
      barrierLabel: '关闭箭头菜单',
      barrierColor: const Color(0x01000000),
      transitionDuration: FluentMotion.fast,
      pageBuilder: (dialogContext, animation, secondaryAnimation) {
        final size = overlayBox?.size ?? MediaQuery.sizeOf(context);
        final local = overlayBox == null
            ? global
            : overlayBox.globalToLocal(global);
        final left = local.dx
            .clamp(8.0, math.max(8.0, size.width - 148.0 - 8))
            .toDouble();
        final top = local.dy
            .clamp(8.0, math.max(8.0, size.height - 52.0 - 8))
            .toDouble();
        return Stack(
          children: [
            Positioned(
              left: left,
              top: top,
              child: _ArrowContextMenu(
                onDelete: () => Navigator.of(dialogContext).pop(true),
              ),
            ),
          ],
        );
      },
    );
    if (!mounted || shouldDelete != true) {
      return;
    }
    unawaited(_removeArrow(arrow));
  }

  Future<void> _removeArrow(ArrowRef arrow) async {
    if (_selectedArrow == arrow) {
      setState(() => _selectedArrow = null);
    }
    await widget.boardController.removeArrow(arrow.sourceId, arrow.targetId);
    widget.syncController.onLocalChange();
  }

  void _deleteSelectedArrow() {
    final arrow = _selectedArrow;
    if (arrow != null) {
      unawaited(_removeArrow(arrow));
    }
  }

  void _deleteSelectedCards() {
    final ids = _selectedCardIds
        .where((id) {
          final card = widget.boardController.byId(id);
          return card != null &&
              !card.isDeleted &&
              card.placement == CardPlacement.board;
        })
        .toList(growable: false);
    if (ids.isEmpty) {
      setState(_selectedCardIds.clear);
      return;
    }
    final positions = <String, Offset>{
      for (final entry in _computeLayout().rects.entries)
        entry.key: entry.value.topLeft,
    };
    setState(_selectedCardIds.clear);
    unawaited(_deleteCards(ids, positions));
  }

  Future<void> _deleteCards(
    List<String> ids,
    Map<String, Offset> positions,
  ) async {
    for (final id in ids) {
      await widget.boardController.deleteCard(id, currentPositions: positions);
    }
    widget.syncController.onLocalChange();
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) {
      return KeyEventResult.ignored;
    }
    if (event.logicalKey == LogicalKeyboardKey.delete) {
      if (_selectedArrow != null) {
        _deleteSelectedArrow();
        return KeyEventResult.handled;
      }
      if (_selectedCardIds.isNotEmpty) {
        _deleteSelectedCards();
        return KeyEventResult.handled;
      }
    }
    if (event.logicalKey == LogicalKeyboardKey.backspace &&
        _selectedArrow != null) {
      _deleteSelectedArrow();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      if (_selectedArrow != null || _selectedCardIds.isNotEmpty) {
        setState(() {
          _selectedArrow = null;
          _selectedCardIds.clear();
        });
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  Future<void> _acceptTrayCard(DragTargetDetails<CardDragData> details) async {
    final boardObject = _boardStackKey.currentContext?.findRenderObject();
    if (boardObject is! RenderBox) {
      return;
    }
    final local = boardObject.globalToLocal(details.offset);
    final world = BoardGrid.snap(_viewport.toWorld(local));
    await widget.boardController.moveToBoard(
      details.data.card.id,
      world.dx,
      world.dy,
    );
    widget.syncController.onLocalChange();
  }

  String? _boardCardAt(Offset globalPosition, {String? excludeId}) {
    for (final entry in _cardKeys.entries.toList().reversed) {
      if (entry.key == excludeId) {
        continue;
      }
      final renderObject = entry.value.currentContext?.findRenderObject();
      if (renderObject is! RenderBox || !renderObject.hasSize) {
        continue;
      }
      final local = renderObject.globalToLocal(globalPosition);
      if ((Offset.zero & renderObject.size).contains(local)) {
        return entry.key;
      }
    }
    return null;
  }

  Set<String> _marqueeCardIds(Rect screenRect) {
    final worldRect = Rect.fromPoints(
      _viewport.toWorld(screenRect.topLeft),
      _viewport.toWorld(screenRect.bottomRight),
    );
    final layout = _computeLayout();
    return {
      for (final entry in layout.rects.entries)
        if (entry.value.overlaps(worldRect)) entry.key,
    };
  }

  bool _sameSelection(Set<String> next) {
    return next.length == _selectedCardIds.length &&
        next.every(_selectedCardIds.contains);
  }

  void _beginMarquee(PointerDownEvent event) {
    _gestureSuppressed = true;
    _blankTapPointer = null;
    _blankTapDown = null;
    _blankTapMoved = false;
    _lastBlankTapTime = null;
    _lastBlankTapPosition = null;
    setState(() {
      _marqueePointer = event.pointer;
      _marqueeStart = event.localPosition;
      _marqueeRect = null;
      _selectedArrow = null;
      _hoveredArrow = null;
      _selectedCardIds.clear();
    });
  }

  void _updateMarquee(Offset localPosition) {
    final start = _marqueeStart;
    if (_marqueePointer == null || start == null) {
      return;
    }
    final moved = _marqueeRect != null || (localPosition - start).distance >= 4;
    if (!moved) {
      return;
    }
    final rect = Rect.fromPoints(start, localPosition);
    final next = _marqueeCardIds(rect);
    if (_marqueeRect == rect && _sameSelection(next)) {
      return;
    }
    setState(() {
      _marqueeRect = rect;
      _selectedCardIds
        ..clear()
        ..addAll(next);
    });
  }

  void _finishMarquee(Offset localPosition) {
    if (_marqueePointer == null) {
      return;
    }
    _updateMarquee(localPosition);
    setState(() {
      _marqueePointer = null;
      _marqueeStart = null;
      _marqueeRect = null;
    });
  }

  void _cancelMarquee() {
    if (_marqueePointer == null) {
      return;
    }
    setState(() {
      _marqueePointer = null;
      _marqueeStart = null;
      _marqueeRect = null;
      _selectedCardIds.clear();
    });
  }

  void _handlePointerDown(PointerDownEvent event) {
    if ((event.buttons & kPrimaryButton) == 0) {
      return;
    }
    if (HardwareKeyboard.instance.isControlPressed) {
      FocusManager.instance.primaryFocus?.unfocus();
      _boardFocusNode.requestFocus();
      _beginMarquee(event);
      return;
    }
    final hitCardId = _boardCardAt(event.position);
    if (hitCardId == null || !_editingCardIds.contains(hitCardId)) {
      FocusManager.instance.primaryFocus?.unfocus();
      _boardFocusNode.requestFocus();
    }
    if (hitCardId != null) {
      _blankTapPointer = null;
      _blankTapDown = null;
      _blankTapMoved = false;
      _lastBlankTapTime = null;
      _lastBlankTapPosition = null;
      return;
    }
    _blankTapPointer = event.pointer;
    _blankTapDown = event.position;
    _blankTapMoved = false;
  }

  void _handlePointerMove(PointerMoveEvent event) {
    if (event.pointer == _marqueePointer) {
      _updateMarquee(event.localPosition);
      return;
    }
    if (event.pointer != _blankTapPointer || _blankTapDown == null) {
      return;
    }
    if ((event.position - _blankTapDown!).distance > 8) {
      _blankTapMoved = true;
    }
  }

  void _handlePointerUp(PointerUpEvent event) {
    if (event.pointer == _marqueePointer) {
      _finishMarquee(event.localPosition);
      return;
    }
    if (event.pointer != _blankTapPointer) {
      return;
    }
    final moved = _blankTapMoved;
    _blankTapPointer = null;
    _blankTapDown = null;
    _blankTapMoved = false;
    if (moved) {
      _lastBlankTapTime = null;
      _lastBlankTapPosition = null;
      return;
    }
    final lastTime = _lastBlankTapTime;
    final lastPosition = _lastBlankTapPosition;
    final isDoubleTap =
        lastTime != null &&
        lastPosition != null &&
        (event.timeStamp - lastTime).abs() <=
            const Duration(milliseconds: 400) &&
        (event.position - lastPosition).distance <= 8;
    if (!isDoubleTap) {
      _lastBlankTapTime = event.timeStamp;
      _lastBlankTapPosition = event.position;
      return;
    }
    _lastBlankTapTime = null;
    _lastBlankTapPosition = null;
    final world = _viewport.toWorld(event.localPosition);
    final snapped = BoardGrid.snap(world);
    widget.boardController.createBoardDraft(x: snapped.dx, y: snapped.dy);
  }

  void _handlePointerCancel(PointerCancelEvent event) {
    if (event.pointer == _marqueePointer) {
      _cancelMarquee();
      return;
    }
    if (event.pointer == _blankTapPointer) {
      _blankTapPointer = null;
      _blankTapDown = null;
      _blankTapMoved = false;
    }
  }

  void _handlePointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) {
      return;
    }
    final factor = math
        .exp(-event.scrollDelta.dy * 0.0015)
        .clamp(0.65, 1.5)
        .toDouble();
    _viewport.zoomAt(event.localPosition, factor);
  }

  void _handleScaleStart(ScaleStartDetails details) {
    if (_marqueePointer != null || HardwareKeyboard.instance.isControlPressed) {
      _gestureSuppressed = true;
      return;
    }
    _gestureSuppressed = false;
    _gestureFocalPoint = details.localFocalPoint;
    _gestureScale = 1;
  }

  void _handleScaleUpdate(ScaleUpdateDetails details) {
    if (_gestureSuppressed || _marqueePointer != null) {
      return;
    }
    final delta = details.localFocalPoint - _gestureFocalPoint;
    if (delta != Offset.zero) {
      _viewport.panBy(delta);
    }
    final ratio = details.scale / _gestureScale;
    if (ratio.isFinite && ratio > 0 && (ratio - 1).abs() > 0.0001) {
      _viewport.zoomAt(details.localFocalPoint, ratio);
    }
    _gestureFocalPoint = details.localFocalPoint;
    _gestureScale = details.scale;
  }

  ({Offset start, Offset end})? _reorderLineFor(TreeLayout layout) {
    final childId = _reorderChildId;
    final targetIndex = _reorderTargetIndex;
    if (childId == null || targetIndex == null) {
      return null;
    }
    final child = widget.boardController.byId(childId);
    if (child == null) {
      return null;
    }
    final parent = widget.boardController.activeParentOf(child);
    final childRect = layout.rectOf(childId);
    if (parent == null || childRect == null) {
      return null;
    }
    final others = widget.boardController
        .activeChildrenOf(parent.id)
        .where((card) => card.id != childId)
        .toList();
    if (others.isEmpty) {
      return null;
    }
    double? lineY;
    if (targetIndex <= 0) {
      lineY = (layout.rectOf(others.first.id)?.top ?? childRect.top) - 9;
    } else if (targetIndex >= others.length) {
      lineY = (layout.rectOf(others.last.id)?.bottom ?? childRect.bottom) + 9;
    } else {
      final before = layout.rectOf(others[targetIndex - 1].id);
      final after = layout.rectOf(others[targetIndex].id);
      if (before != null && after != null) {
        lineY = (before.bottom + after.top) / 2;
      }
    }
    if (lineY == null) {
      return null;
    }
    return (
      start: Offset(childRect.left, lineY),
      end: Offset(childRect.left + math.min(childRect.width, 190), lineY),
    );
  }

  @override
  Widget build(BuildContext context) {
    return CupertinoPageScaffold(
      backgroundColor: AppPalette.paper,
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 520;
            final topBarHeight = compact ? 88.0 : 56.0;
            final trayHeight = math.min(
              420.0,
              math.max(180.0, constraints.maxHeight - topBarHeight - 24),
            );
            return Stack(
              children: [
                Positioned.fill(child: _buildBoard()),
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: _buildTopBar(context, compact: compact),
                ),
                if (!compact)
                  Positioned(
                    top: topBarHeight + 8,
                    right: 16,
                    child: TrayPanel(
                      controller: widget.boardController,
                      editingCardIds: _editingCardIds,
                      onQuickCapture: _quickCapture,
                      onToggleDone: _handleToggleDone,
                      onDelete: _handleDelete,
                      onFitToText: _handleFitCardToText,
                      onSetKind: _handleSetKind,
                      onResize: _handleResizeCard,
                      onCommitText: _handleCommitText,
                      onEditingChanged: _handleEditingChanged,
                      maxHeight: trayHeight,
                    ),
                  ),
                if (compact)
                  Positioned.fill(
                    child: MobileTrayDock(
                      key: ValueKey(
                        'mobile-tray-${widget.boardController.currentBoardId}',
                      ),
                      controller: widget.boardController,
                      editingCardIds: _editingCardIds,
                      onQuickCapture: _quickCapture,
                      onToggleDone: _handleToggleDone,
                      onDelete: _handleDelete,
                      onFitToText: _handleFitCardToText,
                      onSetKind: _handleSetKind,
                      onResize: _handleResizeCard,
                      onCommitText: _handleCommitText,
                      onEditingChanged: _handleEditingChanged,
                      maxHeight: constraints.maxHeight * 0.5,
                    ),
                  ),
                if (_searchOpen)
                  Positioned(
                    top: topBarHeight + 6,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: InlineSearch(
                        controller: widget.boardController,
                        onSelected: _selectSearchResult,
                        onClose: _closeSearch,
                      ),
                    ),
                  ),
                if (widget.widgetModeController != null)
                  ListenableBuilder(
                    listenable: widget.widgetModeController!,
                    builder: (context, _) {
                      final controller = widget.widgetModeController!;
                      if (!controller.isActive) {
                        return const SizedBox.shrink();
                      }
                      return WidgetModeToolbar(
                        onExit: () => controller.exit(),
                        onOpenSettings: _openWidgetModeSettings,
                      );
                    },
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildTopBar(BuildContext context, {required bool compact}) {
    final actions = <Widget>[
      FluentIconButton(
        key: const ValueKey('board-search-button'),
        icon: CupertinoIcons.search,
        semanticLabel: '搜索',
        active: _searchOpen,
        onPressed: _toggleSearch,
      ),
      FluentIconButton(
        key: const ValueKey('board-trash-button'),
        icon: CupertinoIcons.trash,
        semanticLabel: '回收站',
        onPressed: _openTrash,
      ),
      if (widget.fontSettingsController != null)
        FluentIconButton(
          key: const ValueKey('board-font-settings-button'),
          icon: CupertinoIcons.textformat,
          semanticLabel: '字体设置',
          onPressed: _openFontSettings,
        ),
      FluentIconButton(
        key: const ValueKey('board-sync-settings-button'),
        icon: CupertinoIcons.settings,
        semanticLabel: '同步设置',
        onPressed: _openSyncSettings,
      ),
    ];
    if (compact) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 4, 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: _buildBoardSwitcher(),
                  ),
                ),
                ...actions,
              ],
            ),
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerLeft,
              child: SyncStatus(controller: widget.syncController),
            ),
          ],
        ),
      );
    }
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 4, 12, 4),
        child: Row(
          children: [
            Flexible(
              flex: 2,
              child: Align(
                alignment: Alignment.centerLeft,
                child: _buildBoardSwitcher(),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 3,
              child: Align(
                alignment: Alignment.centerRight,
                child: SyncStatus(controller: widget.syncController),
              ),
            ),
            const SizedBox(width: 8),
            ...actions,
          ],
        ),
      ),
    );
  }

  Widget _buildBoardSwitcher() {
    final name = widget.boardController.currentBoard?.name ?? defaultBoardName;
    return KeyedSubtree(
      key: _boardButtonKey,
      child: FluentButton(
        key: const ValueKey('board-switcher-button'),
        variant: FluentButtonVariant.subtle,
        dense: true,
        semanticLabel: '切换板子：$name',
        onPressed: _openBoardMenu,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(CupertinoIcons.rectangle_stack, size: 15),
            const SizedBox(width: 6),
            Flexible(
              child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
            const SizedBox(width: 2),
            const Icon(CupertinoIcons.chevron_down, size: 12),
          ],
        ),
      ),
    );
  }

  Future<void> _enterWidgetMode() async {
    final controller = widget.widgetModeController;
    if (controller == null || controller.isActive) {
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    final config = controller.config;
    final hasBoard = widget.boardController.boards.any(
      (board) => board.id == config.boardId,
    );
    if (hasBoard) {
      widget.boardController.selectBoard(config.boardId);
    }
    await controller.enter();
  }

  Future<void> _openWidgetModeSettings() async {
    final controller = widget.widgetModeController;
    if (controller == null) {
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    await Navigator.of(context).push<void>(
      CupertinoPageRoute(
        builder: (_) => WidgetModeSettingsPage(
          widgetModeController: controller,
          boardController: widget.boardController,
        ),
      ),
    );
    _scheduleConflictCheck();
  }

  Future<void> _openBoardMenu() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final renderObject = _boardButtonKey.currentContext?.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.hasSize) {
      return;
    }
    final anchorRect =
        renderObject.localToGlobal(Offset.zero) & renderObject.size;
    await showBoardMenu(
      context,
      anchorRect: anchorRect,
      controller: widget.boardController,
      onCreateBoard: (name) async {
        await widget.boardController.createBoard(name);
        widget.syncController.onLocalChange();
        _scheduleConflictCheck();
      },
      onRenameBoard: (boardId, name) async {
        await widget.boardController.renameBoard(boardId, name);
        widget.syncController.onLocalChange();
        _scheduleConflictCheck();
      },
      onEnterWidgetMode:
          widget.widgetModeController != null &&
              !widget.widgetModeController!.isActive
          ? _enterWidgetMode
          : null,
      onOpenWidgetModeSettings: widget.widgetModeController != null
          ? _openWidgetModeSettings
          : null,
    );
  }

  Widget _buildBoard() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, constraints.maxHeight);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _viewport.setViewportSize(size);
          }
        });
        return Focus(
          focusNode: _boardFocusNode,
          autofocus: true,
          onKeyEvent: _handleKeyEvent,
          child: Listener(
            onPointerDown: _handlePointerDown,
            onPointerMove: _handlePointerMove,
            onPointerUp: _handlePointerUp,
            onPointerCancel: _handlePointerCancel,
            onPointerHover: _handlePointerHover,
            onPointerSignal: _handlePointerSignal,
            child: DragTarget<CardDragData>(
              onWillAcceptWithDetails: (details) =>
                  details.data.card.placement == CardPlacement.tray,
              onAcceptWithDetails: (details) {
                unawaited(_acceptTrayCard(details));
              },
              builder: (context, candidates, rejected) {
                final cards = [...widget.boardController.boardCards];
                final layout = _computeLayout();
                if (_draggingCardId != null) {
                  final index = cards.indexWhere(
                    (card) => card.id == _draggingCardId,
                  );
                  if (index >= 0) {
                    cards.add(cards.removeAt(index));
                  }
                }
                final receiving = candidates.isNotEmpty;
                final reorderLine = _reorderLineFor(layout);
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onScaleStart: _handleScaleStart,
                  onScaleUpdate: _handleScaleUpdate,
                  onTapUp: _handleBoardTap,
                  onSecondaryTapUp: _handleBoardSecondaryTap,
                  child: ClipRect(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: AppPalette.paper,
                        border: receiving
                            ? Border.all(color: AppPalette.accent, width: 2)
                            : null,
                      ),
                      child: Stack(
                        key: _boardStackKey,
                        clipBehavior: Clip.none,
                        children: [
                          Positioned.fill(
                            child: CustomPaint(
                              painter: BoardDotGridPainter(
                                offset: _viewport.offset,
                                scale: _viewport.scale,
                              ),
                            ),
                          ),
                          Positioned.fill(
                            child: IgnorePointer(
                              child: CustomPaint(
                                painter: BoardRelationsPainter(
                                  layout: layout,
                                  cards: cards,
                                  viewportOffset: _viewport.offset,
                                  viewportScale: _viewport.scale,
                                  selectedArrow: _selectedArrow,
                                  hoveredArrow: _hoveredArrow,
                                  previewSourceId: _arrowDragSourceId,
                                  previewSourceSide: _arrowDragSide,
                                  previewEnd: _arrowDragPointerWorld,
                                  reorderStart: reorderLine?.start,
                                  reorderEnd: reorderLine?.end,
                                ),
                              ),
                            ),
                          ),
                          if (cards.isEmpty)
                            Positioned.fill(
                              child: IgnorePointer(
                                child: Center(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        '双击空白处，写下一段文字',
                                        style: FluentType.bodyLarge.copyWith(
                                          color: FluentColors.textSecondary,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        '拖动文字调整位置，悬停后可缩放和连接',
                                        style: FluentType.caption.copyWith(
                                          color: FluentColors.textSecondary
                                              .withValues(alpha: 0.78),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          for (final card in cards)
                            _buildBoardCard(card, layout),
                          if (_marqueeRect != null)
                            Positioned.fromRect(
                              rect: _marqueeRect!,
                              child: IgnorePointer(
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: AppPalette.accent.withValues(
                                      alpha: 0.08,
                                    ),
                                    border: Border.all(
                                      color: AppPalette.accent.withValues(
                                        alpha: 0.55,
                                      ),
                                      width: 1,
                                    ),
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                ),
                              ),
                            ),
                          if (_dragAlignment != null &&
                              _dragAlignment!.hasGuides)
                            Positioned.fill(
                              child: IgnorePointer(
                                child: CustomPaint(
                                  painter: BoardAlignmentPainter(
                                    guides: _dragAlignment!.guides,
                                    viewportOffset: _viewport.offset,
                                    viewportScale: _viewport.scale,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }

  Widget _buildBoardCard(Card card, TreeLayout layout) {
    final editing = _editingCardIds.contains(card.id);
    final key = _cardKeys.putIfAbsent(card.id, () => GlobalKey());
    final controller = widget.boardController;
    final touchMode = _usesTouchCardSelection;
    final isChild = controller.activeParentOf(card) != null;
    final isParent = controller.hasChildren(card);
    final baseWorld = layout.rectOf(card.id)?.topLeft ?? Offset(card.x, card.y);
    return _BoardCardHost(
      key: ValueKey('board-card-host-${card.id}'),
      rootKey: key,
      card: card,
      viewport: _viewport,
      baseWorld: baseWorld,
      autoEdit:
          controller.isDraft(card.id) && !_editingCardIds.contains(card.id),
      highlighted:
          _highlightedCardId == card.id ||
          _mountDropTargetId == card.id ||
          _selectedCardIds.contains(card.id),
      isParent: isParent,
      isChild: isChild,
      sortHandlePinned: _selectedSortCardId == card.id,
      touchMode: touchMode,
      onCardTap: touchMode ? () => _handleCardTap(card.id) : null,
      onToggleDone: () => _handleToggleDone(card.id),
      onDelete: () => _handleDelete(card.id),
      onFitToText: editing ? null : () => _handleFitCardToText(card.id),
      onSetKind: (kind) => _handleSetKind(card.id, kind),
      onResize: editing ? null : (patch) => _handleResizeCard(card.id, patch),
      onSizeChanged: (size) => _handleCardSizeChanged(card.id, size),
      onCommitText: (text) => _handleCommitText(card.id, text),
      onEditingChanged: (value) => _handleEditingChanged(card.id, value),
      onDragStarted: editing ? null : () => _handleCardDragStart(card.id),
      onDragMoved: (global, worldDelta) =>
          _handleCardDragMove(card.id, global, worldDelta),
      onDrop: (global, world) => _handleCardDrop(card.id, global, world),
      onDragCancelled: () => _handleCardDragCancelled(card.id),
      onArrowDragStart: editing
          ? null
          : (side, global) => _handleArrowDragStart(card.id, side, global),
      onArrowDragUpdate: editing ? null : _handleArrowDragUpdate,
      onArrowDragEnd: editing ? null : _handleArrowDragEnd,
      onArrowDragCancel: editing ? null : _handleArrowDragCancel,
      onSortStart: isChild && !editing ? () => _handleSortStart(card.id) : null,
      onSortUpdate: isChild && !editing
          ? (global) => _handleSortUpdate(card.id, global)
          : null,
      onSortEnd: isChild && !editing ? () => _handleSortEnd(card.id) : null,
      onSortCancel: isChild && !editing ? _handleSortCancel : null,
    );
  }
}

const double _anchorHitSize = 40;
const double _cardHostPadding = _anchorHitSize / 2;

class _BoardCardHost extends StatefulWidget {
  const _BoardCardHost({
    super.key,
    required this.rootKey,
    required this.card,
    required this.viewport,
    required this.baseWorld,
    required this.autoEdit,
    required this.highlighted,
    required this.isParent,
    required this.isChild,
    required this.sortHandlePinned,
    required this.touchMode,
    required this.onCardTap,
    required this.onToggleDone,
    required this.onDelete,
    required this.onFitToText,
    required this.onSetKind,
    required this.onResize,
    required this.onSizeChanged,
    required this.onCommitText,
    required this.onEditingChanged,
    required this.onDragStarted,
    required this.onDragMoved,
    required this.onDrop,
    required this.onDragCancelled,
    required this.onArrowDragStart,
    required this.onArrowDragUpdate,
    required this.onArrowDragEnd,
    required this.onArrowDragCancel,
    required this.onSortStart,
    required this.onSortUpdate,
    required this.onSortEnd,
    required this.onSortCancel,
  });

  final GlobalKey rootKey;
  final Card card;
  final BoardViewportController viewport;
  final Offset baseWorld;
  final bool autoEdit;
  final bool highlighted;
  final bool isParent;
  final bool isChild;
  final bool sortHandlePinned;
  final bool touchMode;
  final VoidCallback? onCardTap;
  final VoidCallback onToggleDone;
  final VoidCallback onDelete;
  final VoidCallback? onFitToText;
  final ValueChanged<CardKind> onSetKind;
  final ValueChanged<CardSizePatch>? onResize;
  final ValueChanged<Size>? onSizeChanged;
  final ValueChanged<String> onCommitText;
  final ValueChanged<bool> onEditingChanged;
  final VoidCallback? onDragStarted;
  final void Function(Offset globalPosition, Offset worldDelta)? onDragMoved;
  final void Function(Offset globalPosition, Offset worldTopLeft)? onDrop;
  final VoidCallback? onDragCancelled;
  final void Function(ArrowSide side, Offset globalPosition)? onArrowDragStart;
  final ValueChanged<Offset>? onArrowDragUpdate;
  final ValueChanged<Offset>? onArrowDragEnd;
  final VoidCallback? onArrowDragCancel;
  final VoidCallback? onSortStart;
  final ValueChanged<Offset>? onSortUpdate;
  final VoidCallback? onSortEnd;
  final VoidCallback? onSortCancel;

  @override
  State<_BoardCardHost> createState() => _BoardCardHostState();
}

class _BoardCardHostState extends State<_BoardCardHost> {
  Offset _dragDelta = Offset.zero;
  Offset _dragStartWorld = Offset.zero;
  Offset _panDownGlobal = Offset.zero;
  Offset _dragStartGlobal = Offset.zero;
  Offset _dragPointerGlobal = Offset.zero;
  Offset _arrowPointerGlobal = Offset.zero;
  bool _dragging = false;
  bool _hovered = false;
  bool _arrowDragging = false;
  bool _sorting = false;

  void _handlePanDown(DragDownDetails details) {
    _panDownGlobal = details.globalPosition;
  }

  void _startDrag(DragStartDetails details) {
    if (widget.onDragStarted == null ||
        HardwareKeyboard.instance.isControlPressed) {
      return;
    }
    setState(() {
      _dragging = true;
      _dragStartWorld = widget.baseWorld;
      _dragStartGlobal = _panDownGlobal;
      _dragPointerGlobal = _panDownGlobal;
      _dragDelta = Offset.zero;
    });
    widget.onDragStarted?.call();
  }

  void _updateDrag(DragUpdateDetails details) {
    if (!_dragging) {
      return;
    }
    _dragPointerGlobal = details.globalPosition;
    _dragDelta = details.globalPosition - _dragStartGlobal;
    final scale = widget.viewport.scale;
    widget.onDragMoved?.call(details.globalPosition, _dragDelta / scale);
  }

  void _finishDrag() {
    if (!_dragging) {
      return;
    }
    final delta = _dragDelta;
    final pointer = _dragPointerGlobal;
    setState(() {
      _dragging = false;
      _dragDelta = Offset.zero;
    });
    final droppedWorld = widget.viewport.toWorld(
      widget.viewport.toScreen(_dragStartWorld) + delta,
    );
    widget.onDrop?.call(pointer, droppedWorld);
  }

  void _cancelDrag() {
    if (!_dragging) {
      return;
    }
    setState(() {
      _dragging = false;
      _dragDelta = Offset.zero;
    });
    widget.onDragCancelled?.call();
  }

  void _handleArrowStart(ArrowSide side, DragStartDetails details) {
    if (HardwareKeyboard.instance.isControlPressed) {
      return;
    }
    _arrowPointerGlobal = details.globalPosition;
    setState(() => _arrowDragging = true);
    widget.onArrowDragStart?.call(side, details.globalPosition);
  }

  void _handleArrowUpdate(DragUpdateDetails details) {
    _arrowPointerGlobal = details.globalPosition;
    widget.onArrowDragUpdate?.call(details.globalPosition);
  }

  void _handleArrowEnd(DragEndDetails details) {
    final pointer = _arrowPointerGlobal;
    setState(() => _arrowDragging = false);
    widget.onArrowDragEnd?.call(pointer);
  }

  void _handleArrowCancel() {
    setState(() => _arrowDragging = false);
    widget.onArrowDragCancel?.call();
  }

  void _startSort() {
    if (widget.onSortStart == null) {
      return;
    }
    setState(() => _sorting = true);
    widget.onSortStart?.call();
  }

  void _finishSort() {
    if (_sorting && mounted) {
      setState(() => _sorting = false);
    }
    widget.onSortEnd?.call();
  }

  void _cancelSort() {
    if (_sorting && mounted) {
      setState(() => _sorting = false);
    }
    widget.onSortCancel?.call();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.viewport,
      builder: (context, _) {
        final scale = widget.viewport.scale;
        final base = widget.viewport.toScreen(widget.baseWorld);
        final showAnchors =
            (_hovered || _arrowDragging) && widget.onArrowDragStart != null;
        final showSortHandle =
            widget.isChild &&
            (widget.sortHandlePinned || _hovered || _sorting) &&
            !_dragging &&
            widget.onSortStart != null;
        return Positioned(
          left: base.dx - _cardHostPadding * scale,
          top: base.dy - _cardHostPadding * scale,
          child: Transform.scale(
            scale: scale,
            alignment: Alignment.topLeft,
            child: MouseRegion(
              onEnter: (_) {
                if (!_hovered && mounted) {
                  setState(() => _hovered = true);
                }
              },
              onExit: (_) {
                if (_hovered && mounted && !_arrowDragging) {
                  setState(() => _hovered = false);
                }
              },
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  AnimatedOpacity(
                    duration: const Duration(milliseconds: 120),
                    curve: Curves.easeOut,
                    opacity: _dragging ? 0.55 : 1,
                    child: Padding(
                      padding: const EdgeInsets.all(_cardHostPadding),
                      child: GestureDetector(
                        key: widget.rootKey,
                        behavior: HitTestBehavior.opaque,
                        onPanDown: widget.onDragStarted == null
                            ? null
                            : _handlePanDown,
                        onPanStart: widget.onDragStarted == null
                            ? null
                            : _startDrag,
                        onPanUpdate: widget.onDragStarted == null
                            ? null
                            : _updateDrag,
                        onPanEnd: widget.onDragStarted == null
                            ? null
                            : (_) => _finishDrag(),
                        onPanCancel: widget.onDragStarted == null
                            ? null
                            : _cancelDrag,
                        child: CardWidget(
                          card: widget.card,
                          autoEdit: widget.autoEdit,
                          onTap: widget.onCardTap,
                          highlighted: widget.highlighted,
                          isParent: widget.isParent,
                          dragging: _dragging,
                          gestureScale: widget.viewport.scale,
                          maxWidth: 620,
                          onToggleDone: widget.onToggleDone,
                          onDelete: widget.onDelete,
                          onFitToText: widget.onFitToText,
                          onSetKind: widget.onSetKind,
                          onResize: widget.onResize,
                          onSizeChanged: widget.onSizeChanged,
                          onCommitText: widget.onCommitText,
                          onEditingChanged: widget.onEditingChanged,
                          liftOnHover: false,
                        ),
                      ),
                    ),
                  ),
                  if (showSortHandle || showAnchors)
                    Positioned.fill(
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          if (showAnchors) ...[
                            Positioned(
                              top: 0,
                              left: _cardHostPadding,
                              right: _cardHostPadding,
                              height: _anchorHitSize,
                              child: Center(
                                child: _ConnectionPoint(
                                  side: ArrowSide.top,
                                  onStart: _handleArrowStart,
                                  onUpdate: _handleArrowUpdate,
                                  onEnd: _handleArrowEnd,
                                  onCancel: _handleArrowCancel,
                                ),
                              ),
                            ),
                            Positioned(
                              right: 0,
                              top: _cardHostPadding,
                              bottom: _cardHostPadding,
                              width: _anchorHitSize,
                              child: Center(
                                child: _ConnectionPoint(
                                  side: ArrowSide.right,
                                  onStart: _handleArrowStart,
                                  onUpdate: _handleArrowUpdate,
                                  onEnd: _handleArrowEnd,
                                  onCancel: _handleArrowCancel,
                                ),
                              ),
                            ),
                            Positioned(
                              bottom: 0,
                              left: _cardHostPadding,
                              right: _cardHostPadding,
                              height: _anchorHitSize,
                              child: Center(
                                child: _ConnectionPoint(
                                  side: ArrowSide.bottom,
                                  onStart: _handleArrowStart,
                                  onUpdate: _handleArrowUpdate,
                                  onEnd: _handleArrowEnd,
                                  onCancel: _handleArrowCancel,
                                ),
                              ),
                            ),
                            Positioned(
                              left: 0,
                              top: _cardHostPadding,
                              bottom: _cardHostPadding,
                              width: _anchorHitSize,
                              child: Center(
                                child: _ConnectionPoint(
                                  side: ArrowSide.left,
                                  onStart: _handleArrowStart,
                                  onUpdate: _handleArrowUpdate,
                                  onEnd: _handleArrowEnd,
                                  onCancel: _handleArrowCancel,
                                ),
                              ),
                            ),
                          ],
                          if (showSortHandle)
                            Positioned(
                              left: 0,
                              top: widget.touchMode ? 8 : _cardHostPadding,
                              bottom: widget.touchMode ? 8 : _cardHostPadding,
                              width: widget.touchMode ? 32 : 16,
                              child: Center(
                                child: MouseRegion(
                                  cursor: SystemMouseCursors.grab,
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onPanStart: (_) => _startSort(),
                                    onPanUpdate: (details) => widget
                                        .onSortUpdate
                                        ?.call(details.globalPosition),
                                    onPanEnd: (_) => _finishSort(),
                                    onPanCancel: _cancelSort,
                                    child: SizedBox(
                                      width: widget.touchMode ? 32 : 16,
                                      height: widget.touchMode ? 48 : 24,
                                      child: const Align(
                                        alignment: Alignment.centerLeft,
                                        child: _SortHandle(),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ConnectionPoint extends StatelessWidget {
  const _ConnectionPoint({
    required this.side,
    required this.onStart,
    required this.onUpdate,
    required this.onEnd,
    required this.onCancel,
  });

  final ArrowSide side;
  final void Function(ArrowSide side, DragStartDetails details) onStart;
  final ValueChanged<DragUpdateDetails> onUpdate;
  final ValueChanged<DragEndDetails> onEnd;
  final VoidCallback onCancel;

  Widget _dragRegion({required Widget child}) {
    return MouseRegion(
      cursor: SystemMouseCursors.precise,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanStart: (details) => onStart(side, details),
        onPanUpdate: onUpdate,
        onPanEnd: onEnd,
        onPanCancel: onCancel,
        child: child,
      ),
    );
  }

  Widget _halo() {
    const half = _anchorHitSize / 2;
    return switch (side) {
      ArrowSide.top => Positioned(
        top: 0,
        left: 0,
        right: 0,
        height: half,
        child: _dragRegion(child: const SizedBox.expand()),
      ),
      ArrowSide.right => Positioned(
        top: 0,
        bottom: 0,
        right: 0,
        width: half,
        child: _dragRegion(child: const SizedBox.expand()),
      ),
      ArrowSide.bottom => Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        height: half,
        child: _dragRegion(child: const SizedBox.expand()),
      ),
      ArrowSide.left => Positioned(
        top: 0,
        bottom: 0,
        left: 0,
        width: half,
        child: _dragRegion(child: const SizedBox.expand()),
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: _anchorHitSize,
      height: _anchorHitSize,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Center(
            child: IgnorePointer(
              child: Container(
                width: 4,
                height: 4,
                decoration: BoxDecoration(
                  color: AppPalette.accent.withValues(alpha: 0.72),
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
          _halo(),
          Center(
            child: _dragRegion(child: const SizedBox(width: 14, height: 14)),
          ),
        ],
      ),
    );
  }
}

class _SortHandle extends StatelessWidget {
  const _SortHandle();

  @override
  Widget build(BuildContext context) {
    Widget line() => Container(
      width: 10,
      height: 1.5,
      decoration: BoxDecoration(
        color: AppPalette.accent,
        borderRadius: BorderRadius.circular(1),
      ),
    );
    return Container(
      width: 16,
      height: 22,
      decoration: BoxDecoration(
        color: AppPalette.paper,
        borderRadius: BorderRadius.circular(4),
      ),
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          line(),
          const SizedBox(height: 3),
          line(),
          const SizedBox(height: 3),
          line(),
        ],
      ),
    );
  }
}

class _ArrowContextMenu extends StatelessWidget {
  const _ArrowContextMenu({required this.onDelete});

  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return FluentFlyout(
      width: 140,
      child: FluentMenuItem(
        danger: true,
        onPressed: onDelete,
        child: const Row(
          children: [
            Icon(CupertinoIcons.delete),
            SizedBox(width: 10),
            Expanded(child: Text('删除')),
          ],
        ),
      ),
    );
  }
}
