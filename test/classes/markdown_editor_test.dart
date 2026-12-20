import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:drives/helpers/email_helpers.dart';
import 'package:drives/helpers/helpers.dart';

void main() {
  testWidgets('a bullet being typed leaves the words above it', (tester) async {
    for (final String typed in ['Hello there\n-', 'Hello there\n- ']) {
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(body: MarkdownBody(data: tidyMarkdown(typed)))));
      expect(find.text('Hello there', findRichText: true), findsOneWidget);
    }
  });

  test('--- is a rule, not a heading', () {
    final String html = emailHtml('Some words\n---\nMore', {});
    expect(html, contains('<hr />'));
    expect(html, isNot(contains('<h2')));
  });

  test('a numbered list needs neither a blank line nor the space', () {
    for (final String typed in ['Words\n2. two', 'Words\n\n1.one']) {
      expect(emailHtml(typed, {}), contains('<ol'), reason: typed);
    }
  });

  test('what was already right is left alone', () {
    for (final String markdown in [
      '- one\n- two\n- ',
      '1. one\n2. two',
      '| a | b |\n|---|---|\n| 1 | 2 |',
      '```\ncode\n---\n```',
      '1.5 miles',
    ]) {
      expect(tidyMarkdown(markdown), markdown);
    }
  });

  test('the table headings can be aligned, and are saved so', () {
    final MdStyleSheet style = MdStyleSheet()..setHeadAlign(TextAlign.end);
    final MdStyleSheet again = MdStyleSheet.fromJson(json: style.toJson());
    expect(again.markdownStyleSheet.tableHeadAlign, TextAlign.end);
    expect(
        emailHtml('| a |\n|---|\n| 1 |', {},
            headAlign: again.markdownStyleSheet.tableHeadAlign),
        contains('text-align: right'));
  });

  testWidgets('Undo and Redo go back and forward', (tester) async {
    final TextEditingController text = TextEditingController();
    final UndoHistoryController history = UndoHistoryController();
    text.value = const TextEditingValue(
        text: 'one', selection: TextSelection.collapsed(offset: 3));
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            appBar: AppBar(actions: getActionsButtons(history: history)),
            body: TextField(controller: text, undoController: history))));
    await tester.pump(const Duration(seconds: 1));
    await tester.enterText(find.byType(TextField), 'one two');
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byTooltip('Undo'));
    await tester.pump();
    expect(text.text, 'one');
    await tester.tap(find.byTooltip('Redo'));
    await tester.pump();
    expect(text.text, 'one two');
  });

  test('the shields keep their words off their sides', () {
    final String style = routeLayers(jsonEncode({
      'layers': [
        {'id': 'point-of-interest-shield-layer', 'layout': {}}
      ]
    }));
    expect(jsonDecode(style)['layers'][0]['layout']['icon-text-fit-padding'],
        [5, 16, 5, 16]);
  });
}
