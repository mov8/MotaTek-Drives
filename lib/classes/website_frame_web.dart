import 'dart:js_interop';
import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;

/// [url] in an <iframe> - see WebsitePanel. The website knows it's in the
/// panel by the frame's [name], and sends it messages (its
/// static/js/in-app.js): [onMessage] gets what follows 'motatek-app:' -
/// 'ready' or 'back' - and 'loaded' each time a page loads. Each is then asked
/// whether it has its Back button, so one that has says 'ready' after that.
class WebsiteFrame extends StatefulWidget {
  final Uri url;
  final String name;
  final ValueChanged<String> onMessage;
  const WebsiteFrame(
      {super.key,
      required this.url,
      required this.name,
      required this.onMessage});

  @override
  State<WebsiteFrame> createState() => _WebsiteFrameState();
}

class _WebsiteFrameState extends State<WebsiteFrame> {
  static const String _prefix = 'motatek-app:';
  web.HTMLIFrameElement? _frame;
  late final JSFunction _listener = ((web.Event event) => _hear(event)).toJS;

  /// A page has loaded - any page, an error's included
  void _loaded() {
    if (!mounted) return;
    widget.onMessage('loaded');
    // (not delivered to anyone else's page)
    _frame?.contentWindow
        ?.postMessage('${_prefix}ping'.toJS, widget.url.origin.toJS);
  }

  @override
  void initState() {
    super.initState();
    web.window.addEventListener('message', _listener);
  }

  @override
  void dispose() {
    web.window.removeEventListener('message', _listener);
    super.dispose();
  }

  void _hear(web.Event event) {
    final web.MessageEvent message = event as web.MessageEvent;
    // Only from the website, in this frame - anything can send a message
    if (message.origin != widget.url.origin) return;
    if (!message.source.strictEquals(_frame?.contentWindow as JSAny?).toDart) {
      return;
    }
    final Object? data = message.data?.dartify();
    if (data is String && data.startsWith(_prefix) && mounted) {
      widget.onMessage(data.substring(_prefix.length));
    }
  }

  @override
  Widget build(BuildContext context) => HtmlElementView.fromTagName(
        tagName: 'iframe',
        onElementCreated: (Object element) {
          final web.HTMLIFrameElement frame = element as web.HTMLIFrameElement;
          frame.name = widget.name; // before the page, so it sees it
          frame.title = 'MotaTek website';
          frame.style.border = '0';
          frame.style.width = '100%';
          frame.style.height = '100%';
          frame.addEventListener('load', ((web.Event _) => _loaded()).toJS);
          frame.src = widget.url.toString();
          _frame = frame;
        },
      );
}
