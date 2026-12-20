// Where a conversation starts: at the top on the web, just above the box on
// a phone - and either way a long one shows the newest message.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:drives/models/other_models.dart';
import 'package:drives/screens/messages_detail.dart';
import 'package:drives/theme.dart';

void main() {
  Future<void> show(WidgetTester tester,
      {required bool fromTop, int count = 1}) {
    final TextEditingController draft = TextEditingController();
    addTearDown(draft.dispose);
    return tester.pumpWidget(MaterialApp(
        theme: drivesTheme(),
        home: Scaffold(
            body: MessageThread(messages: [
          for (int i = 1; i <= count; i++)
            Message(id: '$i', sender: 'Mo', message: 'message $i'),
        ], name: 'Mo', controller: draft, onSend: () {}, fromTop: fromTop))));
  }

  testWidgets('a short one starts at the top', (tester) async {
    await show(tester, fromTop: true);

    expect(tester.getTopLeft(find.text('message 1')).dy, lessThan(60));
  });

  testWidgets('or sits just above the box', (tester) async {
    await show(tester, fromTop: false);

    expect(tester.getTopLeft(find.text('message 1')).dy, greaterThan(350));
  });

  testWidgets('a long one shows the newest', (tester) async {
    await show(tester, fromTop: true, count: 40);

    expect(find.text('message 40').hitTestable(), findsOneWidget);
    expect(find.text('message 1').hitTestable(), findsNothing);
  });

  testWidgets('the box to write in lines up with the messages', (tester) async {
    await show(tester, fromTop: true);
    final Finder cards = find.byType(Card);
    Rect face(int i) => tester.getRect(find
        .descendant(of: cards.at(i), matching: find.byType(Material))
        .first);

    // (the message is one received, so on the left; the box is the last card)
    expect(face(1).left, face(0).left);
  });
}
