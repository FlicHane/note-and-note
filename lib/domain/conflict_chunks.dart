enum ConflictPartKind { text, conflict }

class ConflictPart {
  const ConflictPart.text(this.text)
    : kind = ConflictPartKind.text,
      ours = '',
      theirs = '';

  const ConflictPart.conflict({required this.ours, required this.theirs})
    : kind = ConflictPartKind.conflict,
      text = '';

  final ConflictPartKind kind;
  final String text;
  final String ours;
  final String theirs;
}

class ConflictChunks {
  const ConflictChunks._();

  static final RegExp _pattern = RegExp(
    r'^<<<<<<<[^\n]*\n(.*?)^=======\r?\n(.*?)^>>>>>>>[^\n]*(?:\n|$)',
    multiLine: true,
    dotAll: true,
  );

  static List<ConflictPart> parse(String markedText) {
    final parts = <ConflictPart>[];
    var cursor = 0;
    for (final match in _pattern.allMatches(markedText)) {
      if (match.start > cursor) {
        parts.add(ConflictPart.text(markedText.substring(cursor, match.start)));
      }
      parts.add(
        ConflictPart.conflict(
          ours: match.group(1) ?? '',
          theirs: match.group(2) ?? '',
        ),
      );
      cursor = match.end;
    }
    if (cursor < markedText.length) {
      parts.add(ConflictPart.text(markedText.substring(cursor)));
    }
    if (parts.isEmpty) {
      parts.add(ConflictPart.text(markedText));
    }
    return parts;
  }

  static String compose(List<ConflictPart> parts, List<bool> chooseOurs) {
    final out = StringBuffer();
    var conflictIndex = 0;
    for (final part in parts) {
      if (part.kind == ConflictPartKind.text) {
        out.write(part.text);
      } else {
        final useOurs = conflictIndex < chooseOurs.length
            ? chooseOurs[conflictIndex]
            : true;
        out.write(useOurs ? part.ours : part.theirs);
        conflictIndex += 1;
      }
    }
    return out.toString();
  }
}
