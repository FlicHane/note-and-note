import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flics_thing/ui/quick_capture_sheet.dart';

import '../support/fakes.dart';

class _CaptureHost extends StatefulWidget {
  @override
  State<_CaptureHost> createState() => _CaptureHostState();
}

class _CaptureHostState extends State<_CaptureHost> {
  String? _result;
  bool _returned = false;

  Future<void> _open() async {
    final result = await showQuickCaptureSheet(context);
    if (mounted) {
      setState(() {
        _returned = true;
        _result = result;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return CupertinoPageScaffold(
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CupertinoButton(
              key: const ValueKey('open-capture'),
              onPressed: _open,
              child: const Text('打开'),
            ),
            if (_returned)
              Text(
                'result:${_result ?? '<null>'}',
                key: const ValueKey('result'),
              ),
          ],
        ),
      ),
    );
  }
}

void main() {
  testWidgets('输入文字保存后返回文字并关闭弹层', (tester) async {
    await tester.pumpWidget(testApp(_CaptureHost()));
    await tester.tap(find.byKey(const ValueKey('open-capture')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('quick-capture-field')), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('quick-capture-field')),
      '买牛奶',
    );
    await tester.tap(find.byKey(const ValueKey('quick-capture-save')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('quick-capture-field')), findsNothing);
    expect(find.text('result:买牛奶'), findsOneWidget);
  });

  testWidgets('空白保存返回 null，不产生内容', (tester) async {
    await tester.pumpWidget(testApp(_CaptureHost()));
    await tester.tap(find.byKey(const ValueKey('open-capture')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('quick-capture-field')),
      '   ',
    );
    await tester.tap(find.byKey(const ValueKey('quick-capture-save')));
    await tester.pumpAndSettle();

    expect(find.text('result:<null>'), findsOneWidget);
  });
}
