import 'package:drives/helpers/email_helpers.dart';
import 'package:drives/helpers/markdown_helpers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_test/flutter_test.dart';

Future<double> _topOfSecond(WidgetTester tester, String words) async {
  await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: MarkdownBody(data: tidyMarkdown(words)))));
  return tester.getTopLeft(find.text('Two', findRichText: true)).dy;
}

void main() {
  testWidgets('extra blank lines leave a bigger gap', (tester) async {
    final double one = await _topOfSecond(tester, 'One\n\nTwo');
    final double two = await _topOfSecond(tester, 'One\n\n\nTwo');
    final double three = await _topOfSecond(tester, 'One\n\n\n\nTwo');
    expect(two, greaterThan(one));
    expect(three, greaterThan(two));
  });

  test('and in the email, but not inside code', () {
    expect(emailHtml('One\n\n\nTwo', const {}), contains('<p>&nbsp;</p>'));
    expect(tidyMarkdown('```\na\n\n\nb\n```'), '```\na\n\n\nb\n```');
  });
}
