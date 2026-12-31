import 'package:flutter_test/flutter_test.dart';
import 'package:flics_thing/domain/conflict_chunks.dart';

void main() {
  test('解析多个冲突片段并可逐段选择', () {
    const marked =
        '前文\n'
        '<<<<<<< ours\n'
        '本机一\n'
        '=======\n'
        '远端一\n'
        '>>>>>>> theirs\n'
        '中间\n'
        '<<<<<<< ours\n'
        '本机二\n'
        '=======\n'
        '远端二\n'
        '>>>>>>> theirs\n'
        '结尾\n';

    final parts = ConflictChunks.parse(marked);

    expect(
      parts.where((part) => part.kind == ConflictPartKind.conflict),
      hasLength(2),
    );
    expect(
      ConflictChunks.compose(parts, [false, true]),
      '前文\n远端一\n中间\n本机二\n结尾\n',
    );
  });
}
