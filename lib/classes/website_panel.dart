import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';
import '/constants.dart';
import '/theme.dart';
import 'website_frame_stub.dart'
    if (dart.library.js_interop) 'website_frame_web.dart';

/// The web: the website over the whole app, which stays as it was underneath.
///
/// The browser's Back goes back through the website's pages. Once there are
/// none, it would move the app, out of sight - so then it closes the panel,
/// and the app is put back where it was.
Future<void> showWebsitePanel(BuildContext context, Uri url,
    {bool planning = false}) async {
  final GoRouter? router = GoRouter.maybeOf(context);
  final RouteInformationProvider? route = router?.routeInformationProvider;
  final Uri? at = route?.value.uri;
  final NavigatorState navigator = Navigator.of(context, rootNavigator: true);
  final DialogRoute<void> panel = DialogRoute<void>(
      context: context,
      builder: (_) => WebsitePanel(url: url, planning: planning));
  void moved() {
    if (route!.value.uri == at || !panel.isActive) return;
    navigator.removeRoute(panel);
    router!.go('$at');
  }

  route?.addListener(moved);
  try {
    await navigator.push(panel);
  } finally {
    route?.removeListener(moved);
  }
}

/// The website, filling the window. Its own "Plan a drive" button is the way
/// back (the website's static/js/in-app.js). Until it says that's there - and
/// if it never does: the site can't be reached, say - the panel has a bar of
/// its own with the way back.
class WebsitePanel extends StatefulWidget {
  final Uri url;

  /// There's a trip on the map, so the way back is to the plan
  final bool planning;
  const WebsitePanel({super.key, required this.url, this.planning = false});

  /// How long the website has to show its button before the bar appears
  static const Duration patience = Duration(seconds: 2);

  @override
  State<WebsitePanel> createState() => _WebsitePanelState();
}

class _WebsitePanelState extends State<WebsitePanel> {
  bool _bar = false;
  Timer? _waiting;

  @override
  void initState() {
    super.initState();
    _wait();
  }

  @override
  void dispose() {
    _waiting?.cancel();
    super.dispose();
  }

  /// For the website's button - the bar, if it doesn't come
  void _wait() {
    _waiting?.cancel();
    _waiting = Timer(WebsitePanel.patience, () => setState(() => _bar = true));
  }

  void _hear(String message) {
    switch (message) {
      case 'ready':
        _waiting?.cancel();
        if (_bar) setState(() => _bar = false);
      case 'loaded': // a 'ready' follows, from a page with the button
        _wait();
      case 'back':
        Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog.fullscreen(
      backgroundColor: Colors.white,
      // (the map underneath mustn't take the mouse)
      child: PointerInterceptor(
        child: Column(
          children: [
            if (_bar) _backBar(context),
            Expanded(
              // (the key keeps the page as the bar comes and goes)
              key: const ValueKey('website'),
              child: WebsiteFrame(
                  url: widget.url,
                  name: websiteFrameName(planning: widget.planning),
                  onMessage: _hear),
            ),
          ],
        ),
      ),
    );
  }

  Widget _backBar(BuildContext context) => Material(
        color: DrivesColours.current.brand,
        child: Padding(
          padding: const EdgeInsets.all(tileGap),
          child: Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              autofocus: true, // so Esc closes it
              onPressed: () => Navigator.of(context).pop(),
              style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: DrivesColours.current.ink,
                  textStyle: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.bold)),
              icon: const Icon(Icons.close),
              label: Text(widget.planning ? 'Back to plan' : 'Back to Drives'),
            ),
          ),
        ),
      );
}
