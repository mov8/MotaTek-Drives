import 'dart:math';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:markdown/markdown.dart' as md;
import '/helpers/log.dart' as developer;
import '/classes/classes.dart';
import '/services/services.dart';
import '../constants.dart';

final RegExp _fence = RegExp(r'^ {0,3}(```|~~~)');
final RegExp _dashes = RegExp(r'^ {0,3}-+[ \t]*\r?$');
final RegExp _numbered = RegExp(r'^ {0,3}\d{1,2}\. ');
final RegExp _unspaced = RegExp(r'^( {0,3}\d{1,2}\.)(?=[A-Za-z*_\[])');
final RegExp _listLine = RegExp(r'^(\s+\S|\s*([-*+]|\d{1,9}[.)])(\s|$))');

/// What's typed, as it's meant rather than as Markdown has it. A line of
/// dashes under some words made them a heading (or, while a bullet was being
/// typed, hid them): it's a rule or a bullet of its own. A numbered list can
/// follow words without a blank line, or a space after its number. More
/// than one blank line leaves a bigger gap.
String tidyMarkdown(String markdown) {
  final List<String> out = [];
  bool fenced = false;
  int blank = 0; // blank lines just passed
  for (String line in markdown.split('\n')) {
    if (!fenced && line.trim().isEmpty) {
      // Markdown makes one blank line of any number: each one after the first
      // is a paragraph holding a space, so the gap that was typed shows
      if (++blank > 1) out.addAll(['&nbsp;', '']);
      if (blank == 1) out.add(line);
      continue;
    }
    blank = 0;
    if (_fence.hasMatch(line)) {
      fenced = !fenced;
    } else if (!fenced) {
      line = line.replaceFirstMapped(_unspaced, (m) => '${m[1]} ');
      if (out.isNotEmpty && out.last.trim().isNotEmpty) {
        final bool inList = _listLine.hasMatch(out.last);
        final bool dashes =
            _dashes.hasMatch(line) && !(inList && line.trim() == '-');
        if (dashes || (_numbered.hasMatch(line) && !inList)) out.add('');
      }
    }
    out.add(line);
  }
  return out.join('\n');
}

/// shredMarkdown() returns a Map<String, dynamic>:
/// {'title': String, 'subtitle': String, images: List<Map<String, dynamic>}
/// images '{"url": "$src", "caption": "$caption", "align": "$align", "rotation": $rotation, "width": $width, "key": "$key"}');

Future<Map<String, dynamic>> shredMarkdown({required String markdown}) async {
  Map<String, dynamic> elements = {
    'heading': 'Heading',
    'subheading': 'Subheading',
    'images': []
  };
  if (markdown.isNotEmpty) {
    // r'#\s*(.*)' = lines with # followed by 0 or more spaces
    // with any character other than newline in group
    String? getAttr(String key) {
      final reg = RegExp('$key="([^"]+)"');
      return reg.firstMatch(markdown)?.group(1);
    }

    String? getUri() {
      /// regex means find the character group between '(cache/' and ')'
      /// \( = escaped  ( \s* = 0 or more spaces  cache/? = cache followed by 0 or 1 /
      /// (.*) = group of 0 or more of any character  \) = escaped )
      RegExp reg = RegExp(r'\(\s*cache\/*(.*)\)');
      return reg.firstMatch(markdown)?.group(1);
    }

    final title = RegExp(r'#\s*(.*)');
    final match = title.allMatches(markdown);

    var matches = match.map((m) => m.group(0)).toList();
    if (matches.isNotEmpty) {
      elements['heading'] = matches[0]!.split('#').last.trim();
      if (matches.length > 1) {
        elements['subheading'] = matches[1]!.split('#').last.trim();
      }
    }
    final image = RegExp(r'!\[alt\s*(.*)');
    final iMatch = image.allMatches(markdown);
    final iMatches = iMatch.map((i) => i.group(0)).toList();
    List<String> images = [];
    if (iMatches.isNotEmpty) {
      for (int i = 0; i < iMatches.length; i++) {
        final String? src = getUri();
        final String? key = src?.split('.')[0];
        final String? caption = getAttr('caption');
        final String? align = getAttr('align');
        final int rotation = int.tryParse(getAttr('rotation') ?? '') ?? 0;
        final double width = double.tryParse(getAttr('width') ?? '') ?? 300;
        images.add(
            '{"url": "$src", "caption": "$caption", "align": "$align", "rotation": $rotation, "width": $width, "key": "$key"}');
      }
    }
    elements['images'] = images;
  }

  return elements;
}

cacheImages(item) async {
  List<Map<String, dynamic>> images = jsonDecode(item.images);
  for (int i = 0; i < images.length; i++) {}
}

imageBuilder(Uri uri, String? title, String? alt) {
  String text = alt ?? '';
  bool cached = uri.toString().contains('cache');
  String? getAttr(String key) {
    final reg = RegExp('$key="([^":]+)"');
    return reg.firstMatch(text)?.group(1);
  }

  final String? caption = getAttr('caption');
  final String align = getAttr('align') ?? 'center';
  final double rotation = double.tryParse(getAttr('rotation') ?? '') ?? 0.0;
  final double width = double.tryParse(getAttr('width') ?? '') ?? 300.0;

  String? getKey() {
    final reg = RegExp(r'\w*\s*\/*(.*)\.');
    String? key = reg.firstMatch(uri.toString())?.group(1);
    return key!;
  }

  final String key = getKey() ?? ' ';

  MainAxisAlignment mainAlign;
  switch (align) {
    case 'left':
      mainAlign = MainAxisAlignment.start;
      break;
    case 'right':
      mainAlign = MainAxisAlignment.end;
      break;
    default:
      mainAlign = MainAxisAlignment.center;
  }

  // uriString =
  //     'http://10.101.1.216:5001/static/images/home/f9440cb2e8c747c2811bc80ef5653ce6/01a05c9ef8ed7b8f8b0f63363cafa5b9/01a05c9e0e167a1ab481605f26f0f9c2.jpg';

  return Column(
    children: [
      Row(
        mainAxisAlignment: mainAlign,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(0, 10, 0, 0),
            child: Transform.rotate(
              angle: pi *
                  rotation, //2 pi radians = 360  widget.photos[i].rotation * 0.5,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: cached
                    ? Image.memory(
                        MarkdownService().imageRepository.getBytes(key: key),
                        width: width,
                        fit: BoxFit.contain,
                        // Error handling is vital for Web/Mobile
                        errorBuilder: (context, _, __) =>
                            const Icon(Icons.broken_image),
                      )
                    : Image.network(
                        uri.toString(),
                        loadingBuilder: (BuildContext context, Widget child,
                            ImageChunkEvent? loadingProgress) {
                          if (loadingProgress == null) {
                            return child;
                          }
                          return Center(
                            child: CircularProgressIndicator(
                              value: loadingProgress.expectedTotalBytes != null
                                  ? loadingProgress.cumulativeBytesLoaded /
                                      (loadingProgress.expectedTotalBytes ?? 1)
                                  : null,
                            ),
                          );
                        },
                        errorBuilder: (BuildContext context, Object exception,
                            StackTrace? stackTrace) {
                          developer.log(
                              'imageBuilder(),errorBuilder error:${exception.toString()} uri: $urlBase/${uri.toString()}',
                              name: 'error');
                          return ImageMissing(width: width);
                        },
                      ),
              ),
            ),
          ),
        ],
      ),
      if (caption != null) ...[
        Row(
          mainAxisAlignment: mainAlign,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(0, 5, 0, 0),
              child: Text(
                caption,
                style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: Colors.black),
              ),
            ),
          ],
        ),
      ]
    ],
  );
}

/*
below is the cheat-sheet from regxr.com - useful, and has a checker

Character classes 
. any character except new line
\w \d \s  word character (alphanumeric & underscore), digit, whitespace
\W \D \S  not word digit or whitespace
[abc] any of a, b, or c
[^abc] not a, b, or c
[a-g] characters between a & g

Anchors
^abc$ start/end of string
\b \B word, not-word boundary

Escaped characters
\. \* \\ escaped special characters
\t \n \r tab, linefeed, carriage return

Groups & Lookaround in Flutter the group(1) = match[1] match[0] being the whole match line
(abc) capture group
\1 backreference to group #1
(?:abc) no-capturing group
(?=abc) positive lookahead
(?!abc) negative lookahead

Qualifiers & Alternatives
a* a+ a? 0 or more, 1 or more, 0 or 1
a{5} a{2,} exactly 5, two or more
a{1,3} between one and three
a+? a{2,} match as few as possible
ab|cd match ab or cd

there are no spaced between {{< and >}} 
\{ \} = escaped '{' and '}'
\s* = 0 or more spaces
. = any character except line break
* = match 0 or more
? = match as characters as possible

eg String pattern = r'd+.d+';  checks for digit(s).digits(s)
characters that Regex requires escaping .*?[]{}()|^$
in addition Dart requires that \ needs escaping so in literals use \\ 
To create a pattern that contains excluded characters start and end the pattern with '\b'
eg for emails pattern = r'\bw+@w+\b'
*/

class ShortcodeSyntax extends md.InlineSyntax {
  ShortcodeSyntax() : super(_pattern);

  /// regex explanation see cheat-sheet above
  /// \{ \} - escaped reserved characters
  /// \s* - allow spaces between {< and content * means 0 or more
  /// (.*?) - group1 any .* ant alpha numerics ? make it non-greedy ie stop at end
  static const _pattern = r'\{\{<\s*(.*?)\s*>\}\}';
  @override
  bool onMatch(md.InlineParser parser, Match match) {
    try {
      parser.addNode(md.Element.text('shortcode', match[1]!));
      return true;
    } catch (e) {
      developer.log('ShortcodeSyntax() error: {e.toString()}', name: 'error');
      return false;
    }
  }
}

class SpaceShortcodeBuilder extends MarkdownElementBuilder {
  @override
  Widget? visitElementAfter(md.Element element, TextStyle? preferredStyle) {
    final text = element.textContent;
    // Extract height attribute
    double height = 20;
    try {
      /// regex explanation - see cheat-sheet above
      /// \s* = 0 or more spaces - allow spaces
      /// "? = 0 or 1 "s - makes the quotes optional
      /// (\d+) = group with digits in - they're what we're interested in
      final heightMatch =
          RegExp(r'height\s*=\s*"?\s*(\d+)\s*"?').firstMatch(text);
      height = double.tryParse(heightMatch?.group(1) ?? '20') ?? 20.0;
    } catch (e) {
      developer.log('error parsing the double: ${e.toString()}', name: 'error');
    }

    // Return a simple empty box
    return SizedBox(height: height);
  }
}

/// Creates the list of TextStyle attributes as a list of CompactDropdowns
/// It also updates the MarkdownStylesheet

List<CompactDropdown> dropdownsTextStyle(
    String styleKey, MdStyleSheet styleSheet,
    {double width = 80}) {
  TextStyle textStyle = TextStyle();
  try {
    textStyle = styleSheet.getTextStyle(key: styleKey);
  } catch (e) {
    developer.log('error getting textStyle: ${e.toString()}', name: 'error');
  }

  /// Ensure the single instance of MarkdownStyle is updated
  onChanged(value, key) {
    textStyle = switch (key) {
      'fontSize' => textStyle.copyWith(fontSize: fontSizes[value]),
      'fontStyle' => textStyle.copyWith(fontStyle: fontStyles[value]),
      'fontWeight' => textStyle.copyWith(fontWeight: fontWeights[value]),
      'color' => textStyle.copyWith(color: colour[value]),
      _ => textStyle,
    };
    styleSheet.updateTag(
        tag: {'$styleKey': textStyle}); // <-- tag is Map<key TextStyle>
  }

  // The style's names in the tables - the first of each for one that isn't
  Map<String, dynamic> names = textStyle.toDataMap();
  return [
    CompactDropdown(
      heading: 'font size',
      styleKey: 'fontSize',
      value: names['fontSize'] ?? fontSizes.keys.first,
      items: fontSizes.keys.toList(),
      width: width,
      onChanged: onChanged,
    ),
    CompactDropdown(
      heading: 'font style',
      styleKey: 'fontStyle',
      value: names['fontStyle'] ?? fontStyles.keys.first,
      items: fontStyles.keys.toList(),
      width: width,
      onChanged: onChanged,
    ),
    CompactDropdown(
      heading: 'font weight',
      styleKey: 'fontWeight',
      value: names['fontWeight'] ?? fontWeights.keys.first,
      items: fontWeights.keys.toList(),
      width: width,
      onChanged: onChanged,
    ),
    CompactDropdown(
      heading: 'colour',
      styleKey: 'color',
      value: names['color'] ?? colour.keys.first,
      items: colour.keys.toList(),
      width: width,
      onChanged: onChanged,
    ),
  ];
}

/// The table headings' alignment, for the style editor
CompactDropdown dropdownHeadAlign(MdStyleSheet styleSheet) {
  const Map<String, TextAlign> sides = {
    'left': TextAlign.start,
    'centre': TextAlign.center,
    'right': TextAlign.end,
  };
  return CompactDropdown(
    heading: 'align',
    styleKey: 'tableHeadAlign',
    value: sides.keys.firstWhere(
        (side) => sides[side] == styleSheet.markdownStyleSheet.tableHeadAlign,
        orElse: () => 'left'),
    items: sides.keys.toList(),
    width: 80,
    onChanged: (value, _) => styleSheet.setHeadAlign(sides[value]!),
  );
}

MarkdownStyleSheet getBaseStyle() {
  return MarkdownStyleSheet(
    p: TextStyle(
        color: Colors.black,
        fontSize: 18,
        fontStyle: FontStyle.normal,
        fontWeight: FontWeight.normal),
    h1: TextStyle(
        color: Colors.amber, // Colors.blue,
        fontSize: 24,
        fontStyle: FontStyle.normal,
        fontWeight: FontWeight.bold),
    // ink, not blue - blue headings vanished on the pages' blue
    h2: TextStyle(
        color: Color(0xFF011D33),
        fontSize: 22,
        fontStyle: FontStyle.normal,
        fontWeight: FontWeight.bold),
    h3: TextStyle(
        color: Colors.black,
        fontSize: 20,
        fontStyle: FontStyle.normal,
        fontWeight: FontWeight.bold),
    h4: TextStyle(
        color: Colors.black,
        fontSize: 18,
        fontStyle: FontStyle.normal,
        fontWeight: FontWeight.bold),
    tableBody: TextStyle(
        color: Colors.black,
        fontSize: 16,
        fontStyle: FontStyle.normal,
        fontWeight: FontWeight.bold),
    tableHead: TextStyle(
        color: Colors.black,
        fontSize: 18,
        fontStyle: FontStyle.normal,
        fontWeight: FontWeight.bold),
    tableHeadAlign: TextAlign.start,
    blockquote: TextStyle(
        color: Colors.black,
        fontSize: 20,
        fontStyle: FontStyle.normal,
        fontWeight: FontWeight.bold),
    code: TextStyle(
        color: Colors.black,
        fontSize: 16,
        fontStyle: FontStyle.normal,
        fontWeight: FontWeight.bold),
    checkbox: TextStyle(
        color: Colors.black,
        fontSize: 20,
        fontStyle: FontStyle.normal,
        fontWeight: FontWeight.bold),
    listBullet: TextStyle(
        color: Colors.black,
        fontSize: 18,
        fontStyle: FontStyle.normal,
        fontWeight: FontWeight.bold),
    listBulletPadding: EdgeInsets.fromLTRB(0, 5, 5, 0),
  );
}

class MdStyleSheet {
  MarkdownStyleSheet markdownStyleSheet;
  MdStyleSheet({MarkdownStyleSheet? styleSheet})
      : markdownStyleSheet = styleSheet ?? getBaseStyle();

  /// The base style with what was saved laid over it - a value that wasn't
  /// saved (a colour not in the editor's list) stays as the base has it
  factory MdStyleSheet.fromJson({required json}) {
    MarkdownStyleSheet base = getBaseStyle();
    if (json is! Map) return MdStyleSheet(styleSheet: base);
    return MdStyleSheet(
        styleSheet: _over(base, {
      for (var entry in json.entries)
        if (entry.value is Map)
          '${entry.key}':
              textStyleFromMap(Map<String, dynamic>.from(entry.value))
    }).copyWith(
      tableHeadAlign: json['tableHeadAlign'] is String
          ? textAlignFromMap(json['tableHeadAlign'])
          : null,
    ));
  }

  static MarkdownStyleSheet _over(
      MarkdownStyleSheet base, Map<String, TextStyle> styles) {
    TextStyle? of(String key, TextStyle? was) =>
        was?.merge(styles[key]) ?? styles[key];
    return base.copyWith(
      p: of('p', base.p),
      h1: of('h1', base.h1),
      h2: of('h2', base.h2),
      h3: of('h3', base.h3),
      h4: of('h4', base.h4),
      tableBody: of('tableBody', base.tableBody),
      tableHead: of('tableHead', base.tableHead),
      blockquote: of('blockquote', base.blockquote),
      checkbox: of('checkbox', base.checkbox),
      listBullet: of('listBullet', base.listBullet),
      code: of('code', base.code),
    );
  }

  Map<String, dynamic> toJson() {
    return Map<String, dynamic>.from({
      'p': markdownStyleSheet.p?.toDataMap(),
      'h1': markdownStyleSheet.h1?.toDataMap(),
      'h2': markdownStyleSheet.h2?.toDataMap(),
      'h3': markdownStyleSheet.h3?.toDataMap(),
      'h4': markdownStyleSheet.h4?.toDataMap(),
      'tableBody': markdownStyleSheet.tableBody?.toDataMap(),
      'tableHead': markdownStyleSheet.tableHead?.toDataMap(),
      'tableHeadAlign': markdownStyleSheet.tableHeadAlign?.name,
      'blockquote': markdownStyleSheet.blockquote?.toDataMap(),
      'checkbox': markdownStyleSheet.checkbox?.toDataMap(),
      'listBullet': markdownStyleSheet.listBullet?.toDataMap(),
      'code': markdownStyleSheet.code?.toDataMap(),
    });
  }

  dynamic fromJson({required Map<String, dynamic> map}) {
    return {
      'p': textStyleFromMap(map['p']),
      'h1': textStyleFromMap(map['h1']),
      'h2': textStyleFromMap(map['h2']),
      'h3': textStyleFromMap(map['h3']),
      'h4': textStyleFromMap(map['h4']),
      'tableBody': textStyleFromMap(map['tableBody']),
      'tableHead': textStyleFromMap(map['tableHead']),
      'tableheadAlign': TextAlign.values.byName(map['tableHeadAlign']),
      'blockquote': textStyleFromMap(map['blockquote']),
      'checkbox': textStyleFromMap(map['checkbox']),
      'listBullet': textStyleFromMap(map['listBullet']),
      'code': textStyleFromMap(map['code']),
    };
  }

  /// The table headings' side, from the editor
  void setHeadAlign(TextAlign align) =>
      markdownStyleSheet = markdownStyleSheet.copyWith(tableHeadAlign: align);

  /// A style changed in the editor: {tag: its TextStyle}
  updateTag({required Map<String, dynamic> tag}) {
    markdownStyleSheet = _over(
        markdownStyleSheet, {tag.keys.first: tag.values.first as TextStyle});
  }

  TextStyle getTextStyle({required String key}) {
    TextStyle style = TextStyle();
    try {
      /// style = toJson()[key];
      style = textStyleFromMap(toJson()[key]);
    } catch (e) {
      developer.log('error getting TextStyle() getTextStyle(): ${e.toString()}',
          name: 'error');
    }
    return style;
  }
}

MarkdownStyleSheet markdownStyleSheetFromJson(
    {Map<String, dynamic>? jsonStyle}) {
  jsonStyle ??= {};
  return MarkdownStyleSheet(
    p: jsonStyle['p'] ??
        TextStyle(
            color: Colors.black,
            fontSize: 18,
            fontStyle: FontStyle.normal,
            fontWeight: FontWeight.normal),
    h1: jsonStyle['h1'] ??
        TextStyle(
            color: Colors.amber, // Colors.blue,
            fontSize: 24,
            fontStyle: FontStyle.normal,
            fontWeight: FontWeight.bold),
    h2: jsonStyle['h2'] ??
        TextStyle(
            color: Colors.blue, fontSize: 22, fontWeight: FontWeight.bold),
    h3: jsonStyle['h3'] ??
        TextStyle(
            color: Colors.black, fontSize: 20, fontWeight: FontWeight.bold),
    h4: jsonStyle['h4'] ??
        TextStyle(
            color: Colors.black, fontSize: 18, fontWeight: FontWeight.bold),
    tableBody: jsonStyle['tableBody'] ??
        TextStyle(
            color: Colors.black, fontSize: 16, fontWeight: FontWeight.bold),
    tableHead: jsonStyle['tableHead'] ??
        TextStyle(
            color: Colors.black, fontSize: 18, fontWeight: FontWeight.bold),
    tableHeadAlign: jsonStyle['tableHeadAlign'] ?? TextAlign.start,
    blockquote: jsonStyle['blockQuote'] ??
        TextStyle(
            color: Colors.black, fontSize: 20, fontWeight: FontWeight.bold),
    code: jsonStyle['code'] ??
        TextStyle(
            color: Colors.black, fontSize: 16, fontWeight: FontWeight.bold),
    checkbox: jsonStyle['checkbox'] ??
        TextStyle(
            color: Colors.black, fontSize: 20, fontWeight: FontWeight.bold),
    listBullet: jsonStyle['listBullet'] ??
        TextStyle(
            color: Colors.black, fontSize: 18, fontWeight: FontWeight.bold),
    listBulletPadding: EdgeInsets.fromLTRB(0, 5, 5, 0),
  );
}

/// These next two functions are to allow the serialisation of TextStyle
/// The extension adds the method toDataMap to TextStyle()
/// colour, fontWeight, fontSizes and fontStyles are maps held in constants.dart
/// A value that isn't in its table is left out, so the rest of the style is
/// kept - one not in the table (the headings' ink, before it was added)
/// threw, and Shop with no offers showed "Error getting the data"
extension TextStyleSerialization on TextStyle {
  // Convert a single TextStyle to a simple JSON-friendly Map
  Map<String, dynamic> toDataMap() {
    String? nameOf<T>(Map<String, T> table, T? value) {
      for (MapEntry<String, T> entry in table.entries) {
        if (entry.value == value) return entry.key;
      }
      return null;
    }

    return {
      'color': nameOf(colour, color),
      'fontSize': nameOf(fontSizes, fontSize),
      'fontWeight': nameOf(fontWeights, fontWeight),
      'fontStyle': nameOf(fontStyles, fontStyle),
    }..removeWhere((key, value) => value == null);
  }
}

/// The textStyleFromMap() creates the TextStyle from the map created
/// by the TextStyle() extension toDataMap()
TextStyle textStyleFromMap(Map<String, dynamic>? data) => TextStyle(
      color: colour[data?['color']],
      fontSize: fontSizes[data?['fontSize']],
      fontWeight: fontWeights[data?['fontWeight']],
      fontStyle: fontStyles[data?['fontStyle']],
    );

TextAlign textAlignFromMap(String data) {
  if (data == 'end') return TextAlign.end;
  if (data == 'start') return TextAlign.start;
  return TextAlign.center;
}

List<IconButton> getActionsButtons({
  bool code = true,
  required UndoHistoryController history,
  String uploadHint = 'Save',
  VoidCallback? addPressed,
  VoidCallback? removePressed,
  VoidCallback? uploadPressed,
}) {
  // grey when there's nothing to undo or redo
  Widget arrow(IconData icon, bool Function(UndoHistoryValue) can) =>
      ValueListenableBuilder<UndoHistoryValue>(
        valueListenable: history,
        builder: (context, value, _) =>
            Icon(icon, color: can(value) ? null : Colors.grey),
      );
  return [
    if (code) ...[
      IconButton(
        tooltip: 'New',
        onPressed: addPressed,
        icon: const Icon(Icons.note_add_outlined),
      ),
      IconButton(
        tooltip: 'Delete',
        onPressed: removePressed,
        icon: const Icon(Icons.delete_outlined),
      ),
      IconButton(
        tooltip: uploadHint,
        onPressed: uploadPressed,
        icon: const Icon(Icons.upload),
      ),
      IconButton(
        tooltip: 'Undo',
        onPressed: history.undo,
        icon: arrow(Icons.undo_outlined, (value) => value.canUndo),
      ),
      IconButton(
        tooltip: 'Redo',
        onPressed: history.redo,
        icon: arrow(Icons.redo_outlined, (value) => value.canRedo),
      ),
    ],
  ];
}

List<Map<String, dynamic>> markdownOptions = [
  {
    'text': ' Markdown help',
    'iconData': const Icon(Icons.help_outline_outlined,
        size: 30, color: Color.fromRGBO(22, 20, 20, 1)),
    'value': 'help'
  },
  {
    'text': ' Image to left',
    'iconData': Icon(Icons.looks_one_outlined,
        size: 30, color: Color.fromRGBO(22, 20, 20, 1)),
    'value': 'imageLeft'
  },
  {
    'text': ' Image centre',
    'iconData': const Icon(Icons.looks_two_outlined,
        size: 30, color: Color.fromRGBO(22, 20, 20, 1)),
    'value': ' imageCentre'
  },
  {
    'text': 'Image right',
    'iconData': const Icon(Icons.looks_3_outlined,
        size: 30, color: Color.fromRGBO(22, 20, 20, 1)),
    'value': 'imageRight'
  },
  {
    'text': 'Style editor',
    'iconData': const Icon(Icons.line_style_outlined,
        size: 30, color: Color.fromRGBO(22, 20, 20, 1)),
    'value': 'style'
  },
];
