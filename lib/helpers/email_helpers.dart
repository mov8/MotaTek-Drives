import 'package:flutter/material.dart';
import 'package:markdown/markdown.dart' as md;
import '/helpers/markdown_helpers.dart' show tidyMarkdown;
import '/models/email_item.dart';

final RegExp _field = RegExp(r'\{\{\s*(\w+)\s*\}\}');

/// Markdown for the editor's preview: each field shown as what it's called -
/// `<Group name>` - with the brackets escaped, or they'd be taken as HTML
String previewFields(String markdown, EmailKind kind) =>
    markdown.replaceAllMapped(_field, (match) {
      final String? label = kind.fields[match.group(1)];
      return label == null ? match.group(0)! : '\\<$label\\>';
    });

/// The same for the subject, which is plain text
String previewSubject(String subject, EmailKind kind) =>
    subject.replaceAllMapped(_field, (match) {
      final String? label = kind.fields[match.group(1)];
      return label == null ? match.group(0)! : '<$label>';
    });

/// The email's HTML: the Markdown converted as the preview converts it, with
/// the editor's styles ([styles], by tag) written onto each element - email
/// programs take no notice of a style sheet. The server cleans it, and fills
/// in the fields.
String emailHtml(String markdown, Map<String, TextStyle?> styles,
    {TextAlign? headAlign}) {
  final md.Document document =
      md.Document(extensionSet: md.ExtensionSet.gitHubFlavored);
  final List<md.Node> nodes = document
      .parseLines(tidyMarkdown(markdown.replaceAll('\r', '')).split('\n'));
  for (md.Node node in nodes) {
    node.accept(_Styler(styles, headAlign));
  }
  // tidyMarkdown's spacing paragraphs come out empty, which email programs
  // don't show
  return md.renderToHtml(nodes).replaceAll('<p></p>', '<p>&nbsp;</p>');
}

String _css(TextStyle? style) {
  if (style == null) return '';
  final Color? colour = style.color;
  return [
    if (colour != null)
      'color: #${(colour.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}',
    if (style.fontSize != null) 'font-size: ${style.fontSize!.round()}px',
    if (style.fontWeight != null)
      'font-weight: ${style.fontWeight == FontWeight.bold ? 'bold' : 'normal'}',
    if (style.fontStyle != null)
      'font-style: ${style.fontStyle == FontStyle.italic ? 'italic' : 'normal'}',
  ].join('; ');
}

class _Styler implements md.NodeVisitor {
  final Map<String, TextStyle?> styles;
  final TextAlign? headAlign;
  _Styler(this.styles, this.headAlign);

  @override
  void visitText(md.Text text) {}

  @override
  bool visitElementBefore(md.Element element) {
    final String tag = element.tag;
    String css = _css(styles[tag == 'li' ? 'p' : tag]);
    if (tag == 'table') css = 'border-collapse: collapse';
    if (tag == 'th' || tag == 'td') {
      css = [css, 'border: 1px solid #cccccc', 'padding: 4px 8px']
          .where((part) => part.isNotEmpty)
          .join('; ');
    }
    // (a column's own alignment, from the Markdown, comes first)
    if (tag == 'th' && element.attributes['align'] == null) {
      final String side = switch (headAlign) {
        TextAlign.center => 'center',
        TextAlign.end => 'right',
        _ => 'left',
      };
      css = '$css; text-align: $side';
    }
    if (tag == 'img') {
      _picture(element);
    } else if (css.isNotEmpty) {
      element.attributes['style'] = css;
    }
    return true;
  }

  @override
  void visitElementAfter(md.Element element) {}

  /// The editor keeps a picture's width and side in its description:
  /// ![alt image:1 caption="..." align="left" width="200"](...)
  void _picture(md.Element image) {
    final String alt =
        (image.attributes['alt'] ?? '').replaceAll('&quot;', '"');
    String? attribute(String name) =>
        RegExp('$name="([^"]*)"').firstMatch(alt)?.group(1);
    final String? width = attribute('width');
    final String side = switch (attribute('align')) {
      'left' => 'float: left; margin: 0 12px 8px 0',
      'right' => 'float: right; margin: 0 0 8px 12px',
      _ => 'display: block; margin: 0 auto',
    };
    if (alt.contains('=')) {
      image.attributes['alt'] = attribute('caption') ?? '';
    }
    if (int.tryParse(width ?? '') != null) image.attributes['width'] = width!;
    image.attributes['style'] = '$side; max-width: 100%; height: auto';
  }
}
