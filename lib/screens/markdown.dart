import 'dart:async';
import 'package:flutter/material.dart';
import '/helpers/log.dart' as developer;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:pointer_interceptor/pointer_interceptor.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:image_picker/image_picker.dart';
import '/services/services.dart';
import '/classes/classes.dart';
import '/helpers/helpers.dart';
import '/theme.dart';
import '/helpers/email_helpers.dart';
import '/models/email_item.dart';
import '/services/email_service.dart';

/// An email's preview, to the right of the drawer, in place of the Home or
/// Shop page the editor otherwise shows its changes on
class _EmailPreview {
  final EmailKind kind;
  final String Function() subject;
  _EmailPreview(this.kind, this.subject);

  MdStyleSheet getStyle() => MdStyleSheet();
  String getMarkdown() => '';
  String get currentUri => '';

  void update(Map<String, dynamic> data) {
    final MdStyleSheet style = data['style'];
    final String heading = subject().trim();
    MapService().sideDrawerController?.setDetails(Container(
          color: Colors.white,
          width: double.infinity,
          padding: const EdgeInsets.all(24),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                    'Subject: ${heading.isEmpty ? '(none yet)' : previewSubject(heading, kind)}',
                    style:
                        const TextStyle(fontSize: 16, color: Colors.black54)),
                const Divider(height: 24),
                MarkdownBody(
                  data: tidyMarkdown(previewFields(data['data'] ?? '', kind)),
                  imageBuilder: (Uri uri, String? title, String? alt) =>
                      imageBuilder(uri, title, alt),
                  styleSheet: style.markdownStyleSheet,
                ),
              ],
            ),
          ),
        ));
  }

  // (the form looks after its own list of emails)
  void reload() {}
  Future<void> refreshItems({String? select}) async {}
}

class MarkdownForm extends StatefulWidget {
  final Map<String, dynamic> markdownData;
  final String dataType;
  final String uri;
  const MarkdownForm({
    super.key,
    required this.markdownData,
    required this.dataType,
    this.uri = '',
  });
  @override
  State<MarkdownForm> createState() => _MarkdownFormState();
}

class _MarkdownFormState extends State<MarkdownForm> {
  late MdStyleSheet _stylesheet;
  bool _code = true;
  late Map<String, dynamic> _markdownData;
  List<Map<String, dynamic>> _images = [];
  final TextEditingController _textEditingController = TextEditingController();
  late final _controller;
  bool _hidden = true;
  final UndoHistoryController _history = UndoHistoryController();

  /// A new one for each email opened, so Undo doesn't go back into the
  /// one before
  int _document = 0;

  /// The server's id for the item being edited - '' for a new one
  String _uri = '';

  /// Writing an email - null for the Home and Shop pages
  EmailKind? get _kind => EmailKind.ofDataType(widget.dataType);
  final TextEditingController _subject = TextEditingController();
  List<EmailItem> _emails = [];

  @override
  void initState() {
    super.initState();
    final EmailKind? kind = _kind;
    _controller = kind != null
        ? _EmailPreview(kind, () => _subject.text)
        : widget.dataType == 'shop'
            ? MapService().shopController
            : MapService().homeController;
    _stylesheet = _controller!.getStyle();

    _setText(_controller!.getMarkdown());
    _textEditingController.addListener(_textChanged);
    _markdownData = widget.markdownData;
    // Editing the item shown on the page - so it's updated, not added again
    _uri = widget.uri.isNotEmpty ? widget.uri : _controller.currentUri;
    if (kind != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _fetchEmails());
    }
  }

  /// The emails of this kind, with [select] (or the newest) in the editor
  Future<void> _fetchEmails({String? select}) async {
    final List<EmailItem>? emails = await getEmails(_kind!);
    if (!mounted) return;
    if (emails == null) {
      _say("The emails couldn't be fetched");
      return;
    }
    setState(() => _emails = emails);
    EmailItem? chosen;
    for (EmailItem email in emails) {
      if (email.id == select) chosen = email;
    }
    _openEmail(chosen ?? (emails.isEmpty ? null : emails.first));
  }

  /// [email] in the editor - null for a new one
  void _openEmail(EmailItem? email) {
    setState(() {
      _uri = email?.id ?? '';
      _images = [];
      _document++;
      _stylesheet = MdStyleSheet.fromJson(json: email?.style);
    });
    _subject.text = email?.subject ?? '';
    _setText(email?.markdown ?? '');
    _redraw();
  }

  /// With the cursor at the end - Undo takes no notice of text without one
  void _setText(String text) {
    _textEditingController.value = TextEditingValue(
        text: text, selection: TextSelection.collapsed(offset: text.length));
  }

  void _redraw() => _controller?.update({
        'data': _textEditingController.text,
        'style': _stylesheet,
        'images': _images
      });

  void _say(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  /// {{name}} where the cursor is - or at the end
  void _insertField(String name) {
    final TextEditingValue value = _textEditingController.value;
    final String field = '{{$name}}';
    final bool placed = value.selection.start >= 0;
    final int start = placed ? value.selection.start : value.text.length;
    final int end = placed ? value.selection.end : value.text.length;
    _textEditingController.value = TextEditingValue(
        text: value.text.replaceRange(start, end, field),
        selection: TextSelection.collapsed(offset: start + field.length));
  }

  /// Saves the email - whether it was
  Future<bool> _saveEmail() async {
    final String markdown = _textEditingController.text;
    if (_subject.text.trim().isEmpty || markdown.trim().isEmpty) {
      _say('An email needs a subject and some words');
      return false;
    }
    final String id = _uri.isNotEmpty ? _uri : getUuid();
    final MarkdownStyleSheet style = _stylesheet.markdownStyleSheet;
    final result = await saveEmail({
      'uri': id,
      'kind': _kind!.value,
      'subject': _subject.text.trim(),
      'markdown': markdown,
      'style': _stylesheet.toJson(),
      'html': emailHtml(
          markdown,
          {
            'p': style.p,
            'h1': style.h1,
            'h2': style.h2,
            'h3': style.h3,
            'h4': style.h4,
            'blockquote': style.blockquote,
            'code': style.code,
            'th': style.tableHead,
            'td': style.tableBody,
          },
          headAlign: style.tableHeadAlign),
    }, {
      // the pictures added since it was last saved
      for (Map<String, dynamic> image in _images)
        if (markdown.contains('(cache/${image['name']})'))
          image['name']: image['key']
    });
    if (result.problem.isNotEmpty) {
      _say(result.problem);
      return false;
    }
    await _fetchEmails(select: id);
    return true;
  }

  Future<void> _sendTest() async {
    if (await _saveEmail()) _say(await testEmail(_uri));
  }

  Future<void> _deleteEmail() async {
    if (_uri.isEmpty) {
      _say("Nothing to delete - this email hasn't been saved");
      return;
    }
    final bool sure = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Delete this email?'),
            content: Text(previewSubject(_subject.text, _kind!)),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Keep')),
              TextButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Delete')),
            ],
          ),
        ) ??
        false;
    if (!sure || !mounted) return;
    final bool deleted = await deleteEmail(_uri);
    _say(deleted ? 'Deleted' : "Couldn't delete the email");
    if (deleted) await _fetchEmails();
  }

  /// Above an email's words: which one, its subject and a test of it
  Widget _emailHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
      child: Column(
        children: [
          Row(children: [
            Expanded(
              child: DropdownButton<String>(
                isExpanded: true,
                value: _emails.any((email) => email.id == _uri) ? _uri : '',
                items: [
                  const DropdownMenuItem(value: '', child: Text('New email')),
                  for (EmailItem email in _emails)
                    DropdownMenuItem(
                      value: email.id,
                      child: Text(previewSubject(email.subject, _kind!),
                          overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (id) => _openEmail(
                    _emails.where((email) => email.id == id).firstOrNull),
              ),
            ),
            const SizedBox(width: 8),
            TextButton.icon(
              onPressed: _sendTest,
              icon: const Icon(Icons.outgoing_mail),
              label: const Text('Send me a test'),
            ),
          ]),
          TextField(
            controller: _subject,
            decoration: const InputDecoration(labelText: 'Subject'),
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => _redraw(),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _preview?.cancel();
    // Clean up the focus node when the Form is disposed.
    _textEditingController.dispose();
    _history.dispose();
    _subject.dispose();
    super.dispose();
  }

  /// The page beside the drawer shows the Markdown as it's typed - a moment
  /// after the typing stops, so it isn't redrawn for every key. (It only
  /// changed at the end of a word or line.)
  Timer? _preview;
  String _previewed = '';

  void _textChanged() {
    final String text = _textEditingController.text;
    if (text == _previewed) return;
    _preview?.cancel();
    _preview = Timer(const Duration(milliseconds: 250), () {
      if (!mounted) return;
      _previewed = text;
      try {
        _redraw();
      } catch (e) {
        developer.log('Markdown preview update error: ${e.toString()}',
            name: 'error');
      }
    });
  }

  /// portraitView is a simple editor to allow the users to input markdown
  /// there is no syntax checking

  onUpdate(dynamic arg) {
    setState(() => _hidden = !_hidden);
    _redraw(); // with the styles as they've been set
  }

  onCodePressed() {
    setState(() => _code = !_code);
  }

  /// Removes the item being edited from the page, once the user's sure
  onRemovePressed() async {
    if (_kind != null) return _deleteEmail();
    if (_uri.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text("Nothing to delete - this isn't published yet")));
      return;
    }
    final bool sure = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Delete this item?'),
            content: const Text('It will be removed from the page.'),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Keep')),
              TextButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Delete')),
            ],
          ),
        ) ??
        false;
    if (!sure || !mounted) return;
    final bool deleted = await deleteMarkdownItem(widget.dataType, _uri);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(deleted ? 'Deleted' : "Couldn't delete the item")));
    // the page fetches what's left (or its welcome) and the drawer goes back
    // to its tiles
    if (deleted) _controller.reload();
  }

  /// A new page: the editor is cleared (Undo brings the old text back) and
  /// the next upload is a new item, not an update of the one that was open
  onAddPressed() {
    _uri = '';
    _images = [];
    setState(() => _stylesheet = MdStyleSheet());
    _subject.clear();
    _textEditingController.clear();
    _controller?.update({'data': '', 'style': _stylesheet, 'images': _images});
  }

  onUploadPressed() async {
    if (_kind != null) {
      if (await _saveEmail()) _say('Saved');
      return;
    }
    String data = _textEditingController.text;
    Map<String, dynamic> markdownItem =
        {}; // = MarkdownItem(heading: 'Heading', subheading: 'Subheading');
    if (data.isNotEmpty) {
      // r'#\s*(.*)' = lines with # followed by 0 or more spaces
      // with any character other than newline in group
      String? getAttr(String key) {
        final reg = RegExp('$key="([^"]+)"');
        return reg.firstMatch(data)?.group(1);
      }

      String? getUri() {
        /// regex means find the character group between '(cache/' and ')'
        /// \( = escaped  ( \s* = 0 or more spaces  cache/? = cache followed by 0 or 1 /
        /// (.*) = group of 0 or more of any character  \) = escaped )
        final reg = RegExp(r'\(\s*cache\/*(.*)\)');
        return reg.firstMatch(data)?.group(1);
      }

      final title = RegExp(r'#\s*(.*)');
      final match = title.allMatches(data);
      // the server's item id - the one being edited, or a new one
      markdownItem['uri'] = _uri.isNotEmpty ? _uri : getUuid();
      markdownItem['heading'] = ' ';
      markdownItem['subheading'] = ' ';
      markdownItem['images'] = [];
      var matches = match.map((m) => m.group(0)).toList();
      if (matches.isNotEmpty) {
        markdownItem['heading'] = matches[0]!.split('#').last.trim();
        if (matches.length > 1) {
          markdownItem['subheading'] = matches[1]!.split('#').last.trim();
        }
      }
      if (data.isNotEmpty) {
        markdownItem['markdown'] = data;
        markdownItem['style'] = _stylesheet.toJson();
      }

      final image = RegExp(r'!\[alt\s*(.*)');
      final iMatch = image.allMatches(data);
      final iMatches = iMatch.map((i) => i.group(0)).toList();
      List<Map<String, dynamic>> images = [];
      if (iMatches.isNotEmpty) {
        for (int i = 0; i < iMatches.length; i++) {
          final String? src = getUri();
          final String? key = src?.split('.')[0];
          final String? caption = getAttr('caption');
          final String? align = getAttr('align');
          final int rotation = int.tryParse(getAttr('rotation') ?? '') ?? 0;
          final double width = double.tryParse(getAttr('width') ?? '') ?? 300;

          images.add({
            "url": src,
            "caption": caption,
            "align": align,
            "rotation": rotation,
            "width": width,
            "key": key
          });
        }
        markdownItem['images'] = images;
      }
      String result =
          await postMarkdownItem(_uri, widget.dataType, markdownItem);
      // published again from here updates it, not adds another
      if (result == 'OK') {
        _uri = markdownItem['uri'];
        await _controller.refreshItems(select: _uri);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(result == 'OK'
              ? 'Published - restart or revisit the page to see it'
              : result)));
    }
  }

  Widget portraitView() {
    List<FormatEditor> buttons = getButtons(
        styleSheet: _stylesheet, onUpdate: onUpdate, hidden: _hidden);
    return SizedBox(
      height: MediaQuery.of(context).size.height - 250, //
      child: SingleChildScrollView(
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.all(8.0),
              child: Center(
                child: TextField(
                  key: ValueKey(_document),
                  undoController: _history,
                  decoration: InputDecoration(
                    hintText:
                        "Enter Markdown - use the Markdown help from the overflow options menu...",
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: EdgeInsets.all(20),
                  ),
                  controller: _textEditingController,
                  minLines: 50,
                  maxLines: null,
                  expands: false,
                  textCapitalization: TextCapitalization.sentences,
                  style: TextStyle(fontSize: 20, color: Colors.black),
                ),
              ),
            ),
            for (int i = 0; i < buttons.length; i++) ...[
              Positioned(
                top: 10 +
                    (buttons[i].height * i) -
                    (i == 0 ? 0 : (buttons[1].height - buttons[0].height)),
                right: 5,
                child: buttons[i],
              )
            ],
          ],
        ),
      ),
    );
  }

  /// portraitViewMd displays the rendered markdown
  ///
  Widget portraitViewMd() {
    String data = _textEditingController.text;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 50), //   all(8.0),
        child: Center(
          child: SingleChildScrollView(
            child: MarkdownBody(
              data: tidyMarkdown(data),
              imageBuilder: (Uri uri, String? title, String? alt) =>
                  imageBuilder(uri, title, alt),
              styleSheet: _stylesheet.markdownStyleSheet,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    PopupMenuButton overflow = PopupMenuButton(
      itemBuilder: (context) => markdownOptions
          .map<PopupMenuEntry<String>>(
            (e) => PopupMenuItem(
              textStyle: TextStyle(fontSize: 18, color: Colors.black),
              onTap: () async {
                debugPrint('Admin Option: ${e['text']}');
                if (e['value'] == 'help') {
                  _showHelp();
                } else if (e['value'] == 'imageLeft') {
                  insertImage(orientation: 'left');
                } else if (e['value'] == 'imageCentre') {
                  insertImage(orientation: 'centre');
                } else if (e['value'] == 'imageRight') {
                  insertImage(orientation: 'right');
                } else if (e['value'] == 'style') {
                  setState(() => _hidden = false);
                }
              },
              child: Row(
                children: [e['iconData'], Text(e['text'])],
              ),
            ),
          )
          .toList(),
    );

    if (kIsWeb) {
      return ScreensAppBarBottom(
        heading: _kind?.title ??
            (widget.dataType == 'home' ? 'Edit Home page' : 'Edit Shop page'),
        showAction: false, //true,
        overflowPrompts: [
          'Markdown help',
          'Image left',
          'Image centre',
          'Image right',
          'Style editor',
        ],
        overflowIcons: [
          Icon(Icons.help_outline_outlined,
              size: 30, color: Color.fromRGBO(22, 20, 20, 1)),
          Icon(Icons.looks_one_outlined,
              size: 30, color: Color.fromRGBO(22, 20, 20, 1)),
          Icon(Icons.looks_two_outlined,
              size: 30, color: Color.fromRGBO(22, 20, 20, 1)),
          Icon(Icons.looks_3_outlined,
              size: 30, color: Color.fromRGBO(22, 20, 20, 1)),
          Icon(Icons.line_style_outlined,
              size: 30, color: Color.fromRGBO(22, 20, 20, 1)),
        ],
        overflowMethods: [
          _showHelp,
          () => insertImage(orientation: 'left'),
          () => insertImage(orientation: 'centre'),
          () => insertImage(orientation: 'right'),
          () => setState(() => _hidden = false)
        ], // _expanded ? [addMember, editGroup] : [addGroup],
        showOverflow: true,
        actionButtons: [
          if (_kind != null)
            PopupMenuButton<String>(
              tooltip: 'Insert a field',
              icon: const Icon(Icons.data_object),
              onSelected: _insertField,
              itemBuilder: (context) => [
                for (MapEntry<String, String> field in _kind!.fields.entries)
                  PopupMenuItem(value: field.key, child: Text(field.value)),
              ],
            ),
          ...getActionsButtons(
            code: _code,
            history: _history,
            uploadHint: _kind == null ? 'Publish' : 'Save',
            addPressed: onAddPressed,
            removePressed: onRemovePressed,
            uploadPressed: onUploadPressed,
          ),
        ],
        update: false,
        textColor: DrivesColours.current.ink,
        content: _kind == null
            ? portraitView()
            : Column(children: [
                _emailHeader(),
                Expanded(child: portraitView()),
              ]),
      );
    } else {
      return Scaffold(
        backgroundColor: Colors.blue,
        appBar: AppBar(
          automaticallyImplyLeading: false,
          leading: BackButton(
            onPressed: () {
              Navigator.pop(context);
            },
          ),
          title: const Text(
            'Markdown',
            style: TextStyle(
              fontSize: 20,
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
          iconTheme: const IconThemeData(color: Colors.white),
          backgroundColor: Colors.blue,
          toolbarHeight: 40,
          actions: getActionsButtons(
            code: _code,
            history: _history,
            uploadHint: 'Publish',
            uploadPressed: onUploadPressed,
          ),
        ),
        body: _code ? portraitView() : portraitViewMd(),
      );
    }
  }

  /// The images will be stored on the api - /static/images/Markdown_page/user_id
  /// The images will have the user_id added in the api - not before
  /// The images will be held in _imageRepository until they are uploaded
  /// The reference to the image is held in _images name is the filename.
  /// The image is referenced in the markdown as _images[index+1]
  /// orientation is taken from the option chosen from the overflow menu,
  /// and the rotation is in radians atm.

  Future<void> insertImage({String orientation = 'centre'}) async {
    final int had = _images.length;
    await loadImage(-1);
    if (_images.length == had) return; // none chosen
    _images.last['orientation'] = orientation;
    final TextEditingValue value = _textEditingController.value;
    final bool placed = value.selection.start >= 0;
    final int start = placed ? value.selection.start : value.text.length;
    final int end = placed ? value.selection.end : value.text.length;
    final String insertion =
        '![alt image:${_images.length} caption="image ${_images.length}" align="$orientation" width="200" rotation="0" ](cache/${_images.last['name'] ?? ' '})';
    _textEditingController.value = TextEditingValue(
        text: value.text.replaceRange(start, end, insertion),
        selection: TextSelection.collapsed(offset: start + insertion.length));
  }

  Future<void> _showHelp() async {
    // after the menu has closed
    await Future.delayed(const Duration(milliseconds: 300));
    final String help = await rootBundle.loadString('assets/markdown/help.md');
    if (!mounted) return;
    await showDialog(
      context: context,
      builder: (context) => PointerInterceptor(
        child: AlertDialog(
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(child: MarkdownBody(data: help)),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Close')),
          ],
        ),
      ),
    );
  }

  /// Handling images:
  /// User selects image from gallery - image remains in _imageRepository
  /// User saves the Markdown image gets uploaded to api
  /// The Markdown identifier holds the api url and position metadata
  /// On viewing the Markdown the image gets pulled from api and rendered
  Future<void> loadImage(int id) async {
    final ImagePicker picker = ImagePicker();
    final XFile? xImage = await picker.pickImage(source: ImageSource.gallery);
    if (xImage != null) {
      try {
        String name = '${getUuid()}.${xImage.name.split(".").last}';
        Uint8List bytes = await xImage.readAsBytes();
        var imageMap = await MarkdownService()
            .imageRepository
            .loadImage(bytes: bytes, uri: name);
        // get the new key's value to access the image
        String key = imageMap.keys.first;
        _images.add({'name': name, 'key': key});
      } catch (e) {
        debugPrint('Error saving temporary image: ${e.toString()}');
      }
    }
  }

  onPostAll(bool save) {
    if (save) {
      postMarkdownItem(widget.uri, widget.dataType, _markdownData);
    }
  }
}
