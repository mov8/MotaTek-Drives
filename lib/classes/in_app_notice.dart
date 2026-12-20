import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '/services/navigation_service.dart';
import '/theme.dart';

/// A notice across the top of Drives while it's being used, as a phone's own
/// notifications pop up - with a vibration, and gone after a few seconds
class InAppNotice {
  static OverlayEntry? _entry;
  static Timer? _timer;

  static const Duration usually = Duration(seconds: 6);

  /// onView, if given, is offered as View - but not over a screen opened on
  /// top of the pages (Settings, say), where the page it goes to would change
  /// out of sight
  static void show(String text,
      {VoidCallback? onView, Duration showFor = InAppNotice.usually}) {
    NavigatorState? navigator = NavigationService().key.currentState;
    OverlayState? overlay = navigator?.overlay;
    if (overlay == null) return;
    if (navigator!.canPop()) onView = null;
    dismiss();
    VoidCallback? view = onView == null
        ? null
        : () {
            dismiss();
            onView!();
          };
    _entry = OverlayEntry(
      builder: (context) => Positioned(
        top: 0,
        left: 0,
        right: 0,
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 500),
              child: Card(
                margin: const EdgeInsets.all(8),
                color: Colors.white,
                elevation: 10,
                child: ListTile(
                  onTap: view,
                  leading: Icon(Icons.notifications_active,
                      color: DrivesColours.current.brand, size: 30),
                  title: Text(text,
                      style:
                          const TextStyle(fontSize: 18, color: Colors.black)),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    if (view != null)
                      TextButton(
                          onPressed: view,
                          child: const Text('View',
                              style: TextStyle(fontSize: 18))),
                    const IconButton(
                        tooltip: 'Close',
                        icon: Icon(Icons.close, color: Colors.black54),
                        onPressed: dismiss),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    overlay.insert(_entry!);
    HapticFeedback.vibrate();
    _timer = Timer(showFor, dismiss);
  }

  static void dismiss() {
    _timer?.cancel();
    _timer = null;
    _entry?.remove();
    _entry = null;
  }
}
