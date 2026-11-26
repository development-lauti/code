import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lauti/message/msg.dart';

void main() {
  testWidgets('a new undo snackbar commits the previous one immediately',
      (tester) async {
    late BuildContext ctx;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: Builder(builder: (c) {
        ctx = c;
        return const SizedBox.shrink();
      })),
    ));

    bool? first;
    bool? second;
    UndoMessage('Deleted 1', 'Undo')
        .showUndoSnackBar(ctx)
        .then((v) => first = v);
    await tester.pumpAndSettle();
    UndoMessage('Deleted 2', 'Undo')
        .showUndoSnackBar(ctx)
        .then((v) => second = v);
    await tester.pumpAndSettle();

    expect(first, isFalse);
    expect(second, isNull);
    expect(find.text('Deleted 2'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(second, isTrue);
  });
}
