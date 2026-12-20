// A letter on the web does what clicking its chip does - but never while the
// letter is being typed, or the chips are out of sight.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:drives/classes/chip_shortcuts.dart';

void main() {
  late int edits;
  setUp(() => edits = 0);

  Future<void> show(WidgetTester tester,
          {bool onScreen = true, Widget? beside}) =>
      tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: Column(children: [
        TickerMode(
            enabled: onScreen,
            child: ChipShortcuts(
                shortcuts: {'e': () async => edits++},
                child: const Text('chips'))),
        if (beside != null) beside,
      ]))));

  testWidgets('the letter does what the chip does', (tester) async {
    await show(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyE);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyQ);

    expect(edits, 1);
  });

  testWidgets('not while it is being typed in a box', (tester) async {
    await show(tester, beside: const TextField(autofocus: true));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyE);

    expect(edits, 0);
  });

  testWidgets('not with Ctrl held - that is the browser\'s', (tester) async {
    await show(tester);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyE);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);

    expect(edits, 0);
  });

  testWidgets('not while another page is showing', (tester) async {
    await show(tester, onScreen: false);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyE);

    expect(edits, 0);
  });

  testWidgets('not while a dialog is open', (tester) async {
    await show(tester);
    showDialog(
        context: tester.element(find.text('chips')),
        builder: (_) => const AlertDialog(title: Text('Sure?')));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyE);

    expect(edits, 0);
  });

  group("a drawer's chips beside the map's", () {
    late int saves;
    setUp(() => saves = 0);

    Widget drawer({bool open = true}) => ShortcutsScope(
        enabled: open,
        child: ChipShortcuts(
            panel: true,
            shortcuts: {'e': () async => saves++},
            child: const Text('drawer chips')));

    testWidgets('the drawer has the key while it shows', (tester) async {
      await show(tester, beside: drawer());
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.keyE);

      expect(saves, 1);
      expect(edits, 0);
      expect(ChipShortcuts.claimed.value, {'e'});
    });

    testWidgets('put away, the map has it back', (tester) async {
      await show(tester, beside: drawer());
      await show(tester, beside: drawer(open: false));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.keyE);

      expect(saves, 0);
      expect(edits, 1);
      expect(ChipShortcuts.claimed.value, isEmpty);
    });

    testWidgets('of two showing it, only the last answers', (tester) async {
      await show(tester, beside: Column(children: [drawer(), drawer()]));
      await tester.sendKeyEvent(LogicalKeyboardKey.keyE);

      expect(saves, 1);
    });

    testWidgets("a dialog's own chips answer", (tester) async {
      await show(tester);
      showDialog(
          context: tester.element(find.text('chips')),
          builder: (_) => Dialog(child: drawer()));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.keyE);

      expect(saves, 1);
      expect(edits, 0);
    });
  });

  test('a key that is not in the label goes in front of it', () {
    expect(ChipShortcuts.keyed('All OK', '1').toPlainText(), '1  All OK');
    expect(ChipShortcuts.keyed('Write a message', 'w').toPlainText(),
        'Write a message');
  });
}
