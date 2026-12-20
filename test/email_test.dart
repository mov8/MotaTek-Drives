import 'package:drives/helpers/email_helpers.dart';
import 'package:drives/helpers/markdown_helpers.dart';
import 'package:drives/models/email_item.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the preview shows each field by name', () {
    expect(previewFields('Hi {{member_name}} {{nothing}}', EmailKind.group),
        r'Hi \<First name\> {{nothing}}');
    expect(previewSubject('{{group_drive_name}} soon', EmailKind.drive),
        '<Group drive name> soon');
  });

  test('the HTML keeps the fields and carries the styles', () {
    final String html = emailHtml(
        '# {{group_drive_name}}\n\nSee you on **{{group_drive_date}}**\n\n'
        '![alt image:1 caption="The Bell" align="left" width="200" '
        'rotation="0" ](cache/a.jpg)',
        {'h1': const TextStyle(color: Color(0xFFFF0000), fontSize: 24)});
    expect(html,
        contains('<h1 style="color: #ff0000; font-size: 24px">'));
    expect(html, contains('{{group_drive_name}}</h1>'));
    expect(html, contains('<strong>{{group_drive_date}}</strong>'));
    expect(html, contains('src="cache/a.jpg"'));
    expect(html, contains('alt="The Bell"'));
    expect(html, contains('width="200"'));
    expect(html, contains('float: left'));
  });

  test('a saved style is applied, and one changed in the editor kept', () {
    final MdStyleSheet saved = MdStyleSheet.fromJson(json: {
      'p': {'fontSize': '22 pt'},
    });
    expect(saved.markdownStyleSheet.p!.fontSize, 22);
    expect(saved.markdownStyleSheet.p!.color, isNotNull); // the base's
    saved.updateTag(tag: {'h1': const TextStyle(fontSize: 28)});
    expect(saved.markdownStyleSheet.h1!.fontSize, 28);
    expect(saved.markdownStyleSheet.p!.fontSize, 22);
    expect(MdStyleSheet.fromJson(json: saved.toJson())
        .markdownStyleSheet.h1!.fontSize, 28);
  });
}
