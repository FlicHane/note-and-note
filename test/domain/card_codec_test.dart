import 'package:flutter_test/flutter_test.dart';
import 'package:flics_thing/domain/card.dart';
import 'package:flics_thing/domain/card_codec.dart';

void main() {
  group('CardCodec', () {
    test('多行中文和特殊字符往返一致', () {
      final card = Card(
        id: 'card-01',
        text: '第一行：买牛奶\n第二行：<tag> & "引号"\n---\n最后一行',
        done: true,
        placement: CardPlacement.board,
        x: -128.5,
        y: 42.25,
        createdAt: DateTime.utc(2026, 12, 31, 8, 30),
        deletedAt: DateTime.utc(2027, 1, 2, 9),
      );

      final encoded = CardCodec.encode(card);
      final decoded = CardCodec.decode(encoded);

      expect(decoded, card);
      expect(String.fromCharCodes(encoded), contains('flic-card 1\n'));
      expect(String.fromCharCodes(encoded), isNot(contains('\r\n')));
    });

    test('空正文也可以往返', () {
      final card = Card(
        id: 'empty',
        text: '',
        done: false,
        placement: CardPlacement.tray,
        x: 0,
        y: 0,
        createdAt: DateTime.utc(2026),
      );

      expect(CardCodec.decodeText(CardCodec.encodeText(card)), card);
    });

    test('格式错误时抛出 FormatException', () {
      expect(
        () => CardCodec.decodeText('not-a-card\n---\n正文'),
        throwsFormatException,
      );
      expect(
        () => CardCodec.decodeText(
          'flic-card 1\nid: x\ndone: yes\nplacement: tray\n'
          'x: 0\ny: 0\ncreatedAt: 2026-01-01T00:00:00Z\ndeletedAt: \n---\n',
        ),
        throwsFormatException,
      );
    });
  });
}
