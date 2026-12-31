import 'dart:io';

import 'package:git_dart/git_dart.dart';
import 'package:path/path.dart' as p;

import '../domain/board.dart';
import '../domain/card.dart';
import '../domain/card_codec.dart';

class CardRepository {
  CardRepository._(this.rootPath) : _memoryCards = null, _memoryBoards = null;

  CardRepository.inMemory()
    : rootPath = 'memory://flics-thing',
      _memoryCards = <String, Card>{},
      _memoryBoards = <String, Board>{};

  final String rootPath;
  final Map<String, Card>? _memoryCards;
  final Map<String, Board>? _memoryBoards;

  String get cardsDirectory => p.join(rootPath, 'board', 'cards');

  String get boardsDirectory => p.join(rootPath, 'board', 'boards');

  String pathFor(String id) => p.join(cardsDirectory, '$id.card');

  String relativePathFor(String id) => 'board/cards/$id.card';

  String pathForBoard(String id) => p.join(boardsDirectory, '$id.board');

  String relativePathForBoard(String id) => 'board/boards/$id.board';

  static CardRepository open(String rootPath) {
    final directory = Directory(rootPath)..createSync(recursive: true);
    Directory(p.join(rootPath, 'board', 'cards')).createSync(recursive: true);
    Directory(p.join(rootPath, 'board', 'boards')).createSync(recursive: true);

    final absoluteRoot = p.normalize(directory.absolute.path);
    final gitDirectory = p.join(absoluteRoot, '.git');
    if (!Directory(gitDirectory).existsSync()) {
      final repository = Repository.init(directory.path);
      try {
        _ensureInitialCommit(repository);
      } finally {
        repository.close();
      }
    } else {
      final found = Repository.at(gitDirectory, workTree: absoluteRoot);
      try {
        _ensureInitialCommit(found);
      } finally {
        found.close();
      }
    }
    return CardRepository._(absoluteRoot);
  }

  static void _ensureInitialCommit(Repository repository) {
    const name = "Note and Note";
    const email = 'flics-thing@local';
    final writer = ConfigWriter(repository.gitDirectory);
    writer.set('user.name', name, ConfigScope.local);
    writer.set('user.email', email, ConfigScope.local);
    writer.set('commit.gpgSign', 'false', ConfigScope.local);
    writer.set('core.autocrlf', 'false', ConfigScope.local);
    repository.reloadConfig();

    if (repository.headId != null) {
      return;
    }

    final fixedTime = DateTime.utc(2026, 1, 1);
    final identity = Identity(
      name: name,
      email: email,
      seconds: fixedTime.millisecondsSinceEpoch ~/ 1000,
      timezone: '+0000',
    );
    final tree = Tree.build(const []);
    repository.writeObject(tree);
    repository.commitTree(
      tree: tree.id,
      message: 'Initialize board',
      author: identity,
      committer: identity,
      parents: const [],
      updateHead: true,
      reflogMessage: 'commit (initial)',
      sign: false,
    );
  }

  List<Card> loadAll() {
    final memory = _memoryCards;
    if (memory != null) {
      final cards = memory.values.toList()
        ..sort((a, b) => a.id.compareTo(b.id));
      return cards;
    }
    final directory = Directory(cardsDirectory);
    if (!directory.existsSync()) {
      return const [];
    }
    final files =
        directory
            .listSync(followLinks: false)
            .whereType<File>()
            .where((file) => file.path.endsWith('.card'))
            .toList()
          ..sort((a, b) => a.path.compareTo(b.path));
    return [for (final file in files) _decodeFile(file)];
  }

  Card _decodeFile(File file) {
    try {
      return CardCodec.decode(file.readAsBytesSync());
    } on FormatException catch (error) {
      throw FormatException(
        '卡片文件 ${p.basename(file.path)} 无效: ${error.message}',
      );
    }
  }

  List<Board> loadBoards() {
    final memory = _memoryBoards;
    if (memory != null) {
      final boards = memory.values.toList()
        ..sort((a, b) {
          final byTime = a.createdAt.compareTo(b.createdAt);
          return byTime != 0 ? byTime : a.id.compareTo(b.id);
        });
      return boards;
    }
    final directory = Directory(boardsDirectory);
    if (!directory.existsSync()) {
      return const [];
    }
    final files =
        directory
            .listSync(followLinks: false)
            .whereType<File>()
            .where((file) => file.path.endsWith('.board'))
            .toList()
          ..sort((a, b) => a.path.compareTo(b.path));
    return [for (final file in files) _decodeBoardFile(file)];
  }

  Board _decodeBoardFile(File file) {
    try {
      return BoardCodec.decode(file.readAsBytesSync());
    } on FormatException catch (error) {
      throw FormatException(
        '板子文件 ${p.basename(file.path)} 无效: ${error.message}',
      );
    }
  }

  Future<void> save(Card card) async {
    final memory = _memoryCards;
    if (memory != null) {
      memory[card.id] = card;
      return;
    }
    final target = File(pathFor(card.id));
    target.parent.createSync(recursive: true);
    final temporary = File(
      p.join(
        cardsDirectory,
        '.${card.id}.${DateTime.now().microsecondsSinceEpoch}.tmp',
      ),
    );
    try {
      await temporary.writeAsBytes(CardCodec.encode(card), flush: true);
      try {
        await temporary.rename(target.path);
      } on FileSystemException {
        if (target.existsSync()) {
          await target.delete();
        }
        await temporary.rename(target.path);
      }
    } finally {
      if (temporary.existsSync()) {
        await temporary.delete();
      }
    }
  }

  Future<void> saveBoard(Board board) async {
    final memory = _memoryBoards;
    if (memory != null) {
      memory[board.id] = board;
      return;
    }
    final target = File(pathForBoard(board.id));
    target.parent.createSync(recursive: true);
    final temporary = File(
      p.join(
        boardsDirectory,
        '.${board.id}.${DateTime.now().microsecondsSinceEpoch}.tmp',
      ),
    );
    try {
      await temporary.writeAsBytes(BoardCodec.encode(board), flush: true);
      try {
        await temporary.rename(target.path);
      } on FileSystemException {
        if (target.existsSync()) {
          await target.delete();
        }
        await temporary.rename(target.path);
      }
    } finally {
      if (temporary.existsSync()) {
        await temporary.delete();
      }
    }
  }

  Future<void> permanentDelete(String id) async {
    final memory = _memoryCards;
    if (memory != null) {
      memory.remove(id);
      return;
    }
    final file = File(pathFor(id));
    if (file.existsSync()) {
      await file.delete();
    }
  }

  String? readRaw(String relativePath) {
    final memory = _memoryCards;
    if (memory != null) {
      final prefix = 'board/cards/';
      if (relativePath.startsWith(prefix) && relativePath.endsWith('.card')) {
        final id = relativePath.substring(
          prefix.length,
          relativePath.length - '.card'.length,
        );
        final card = memory[id];
        return card == null ? null : CardCodec.encodeText(card);
      }
      const boardPrefix = 'board/boards/';
      if (relativePath.startsWith(boardPrefix) &&
          relativePath.endsWith('.board')) {
        final id = relativePath.substring(
          boardPrefix.length,
          relativePath.length - '.board'.length,
        );
        final board = _memoryBoards?[id];
        return board == null ? null : BoardCodec.encodeText(board);
      }
      return null;
    }
    final file = File(
      p.join(rootPath, relativePath.replaceAll('/', p.separator)),
    );
    return file.existsSync() ? file.readAsStringSync() : null;
  }

  Future<void> writeRaw(String relativePath, String content) async {
    if (_memoryCards != null) {
      return;
    }
    final file = File(
      p.join(rootPath, relativePath.replaceAll('/', p.separator)),
    );
    file.parent.createSync(recursive: true);
    final temporary = File(
      '${file.path}.${DateTime.now().microsecondsSinceEpoch}.tmp',
    );
    try {
      await temporary.writeAsString(content, flush: true);
      try {
        await temporary.rename(file.path);
      } on FileSystemException {
        if (file.existsSync()) {
          await file.delete();
        }
        await temporary.rename(file.path);
      }
    } finally {
      if (temporary.existsSync()) {
        await temporary.delete();
      }
    }
  }
}
