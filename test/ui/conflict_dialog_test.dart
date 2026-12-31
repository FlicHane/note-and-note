import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flics_thing/data/sync_types.dart';
import 'package:flics_thing/ui/conflict_dialog.dart';

import '../support/fakes.dart';

class _ConflictHost extends StatefulWidget {
  const _ConflictHost(this.conflict);

  final CardConflict conflict;

  @override
  State<_ConflictHost> createState() => _ConflictHostState();
}

class _ConflictHostState extends State<_ConflictHost> {
  ConflictDialogChoice? choice;

  Future<void> _open() async {
    final result = await showConflictDialog(context, widget.conflict);
    if (mounted) {
      setState(() => choice = result);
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
              key: const ValueKey('open-conflict'),
              onPressed: _open,
              child: const Text('打开'),
            ),
            if (choice != null) Text('choice:${choice!.name}'),
          ],
        ),
      ),
    );
  }
}

const _conflict = CardConflict(
  cardId: 'same',
  relativePath: 'board/cards/same.card',
  localText: 'flic-card 1\nid: same\n---\n本机文字',
  remoteText: 'flic-card 1\nid: same\n---\n对方文字',
  markedText: '',
);

void main() {
  testWidgets('显示三个选项且返回键不能关闭弹窗', (tester) async {
    await tester.pumpWidget(testApp(const _ConflictHost(_conflict)));
    await tester.tap(find.byKey(const ValueKey('open-conflict')));
    await tester.pumpAndSettle();

    expect(find.text('发现同步冲突'), findsOneWidget);
    expect(find.byKey(const ValueKey('conflict-keep-local')), findsOneWidget);
    expect(find.byKey(const ValueKey('conflict-use-remote')), findsOneWidget);
    expect(find.byKey(const ValueKey('conflict-merge')), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('发现同步冲突'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('conflict-use-remote')));
    await tester.pumpAndSettle();
    expect(find.text('choice:useRemote'), findsOneWidget);
  });

  testWidgets('合并两份选项返回 merge', (tester) async {
    await tester.pumpWidget(testApp(const _ConflictHost(_conflict)));
    await tester.tap(find.byKey(const ValueKey('open-conflict')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('conflict-merge')));
    await tester.pumpAndSettle();
    expect(find.text('choice:merge'), findsOneWidget);
  });
}
