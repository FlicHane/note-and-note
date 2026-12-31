import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flics_thing/ui/app_palette.dart';
import 'package:flics_thing/ui/card_widget.dart';

import '../support/fakes.dart';

void main() {
  testWidgets('点击文字进入编辑，完成后提交新文字', (tester) async {
    String? committed;
    final card = sampleCard(id: 'one', text: '买牛奶');
    await tester.pumpWidget(
      testApp(
        Center(
          child: CardWidget(
            card: card,
            onCommitText: (value) => committed = value,
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('card-text-one')));
    await tester.pump();
    expect(find.byKey(const ValueKey('card-editor-one')), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('card-editor-one')),
      '买牛奶和面包',
    );
    await tester.tap(find.byKey(const ValueKey('card-finish-one')));
    await tester.pump();

    expect(committed, '买牛奶和面包');
    expect(find.byKey(const ValueKey('card-editor-one')), findsNothing);
  });

  testWidgets('勾选和删除按钮分别触发回调', (tester) async {
    var toggled = false;
    var deleted = false;
    await tester.pumpWidget(
      testApp(
        Center(
          child: CardWidget(
            card: sampleCard(id: 'one'),
            onToggleDone: () => toggled = true,
            onDelete: () => deleted = true,
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('card-check-one')));
    await tester.tap(find.byKey(const ValueKey('card-delete-one')));

    expect(toggled, isTrue);
    expect(deleted, isTrue);
  });

  testWidgets('完成卡片变淡并加删除线，取消后恢复', (tester) async {
    Future<TextStyle> pumpWithDone(bool done) async {
      await tester.pumpWidget(
        testApp(
          Center(
            child: CardWidget(
              key: ValueKey('card-$done'),
              card: sampleCard(text: '买牛奶', done: done),
            ),
          ),
        ),
      );
      return tester.widget<Text>(find.text('买牛奶')).style!;
    }

    final doneStyle = await pumpWithDone(true);
    expect(doneStyle.decoration, TextDecoration.lineThrough);
    expect(doneStyle.color, isNot(AppPalette.ink));

    final activeStyle = await pumpWithDone(false);
    expect(activeStyle.decoration, TextDecoration.none);
    expect(activeStyle.color, AppPalette.ink);
  });

  testWidgets('autoEdit 为 true 时自动进入编辑', (tester) async {
    await tester.pumpWidget(
      testApp(
        Center(
          child: CardWidget(
            card: sampleCard(id: 'draft', text: ''),
            autoEdit: true,
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byKey(const ValueKey('card-editor-draft')), findsOneWidget);
  });
}
