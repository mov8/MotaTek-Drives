import '/services/group_drive_service.dart';
import 'dart:async';
import '/helpers/log.dart' as developer;
import 'package:flutter/material.dart';
import '/classes/in_app_notice.dart';
import '/models/models.dart';
import 'maplibre_service.dart';
import 'navigation_service.dart';
import 'push_service.dart';
import 'web_helper.dart';

/// How many messages are waiting to be read - to the user and to their
/// groups - for the badge on the Messages button. Asked of the server every
/// minute while Drives is on screen, and whenever something may have changed.
/// When there are more than there were, a notice says so.
class UnreadMessages {
  static final ValueNotifier<int> count = ValueNotifier(0);

  /// Invitations to events not yet answered - for the badge on the burger
  /// that opens the drawer where they are
  static final ValueNotifier<int> invitations = ValueNotifier(0);
  static Timer? _timer;
  static AppLifecycleListener? _lifecycle;
  // what there was last time, and whose - null until the server has said
  static int? _known;
  static String _knownFor = '';

  // What the server sends a phone for a message (api/v1/socket_events.py) -
  // the count going up gives notice of those
  static const Set<String> _messagePushes = {
    'New message',
    'New group message'
  };

  /// Starts keeping count - once, as the app starts
  static void watch() {
    _timer ??= Timer.periodic(const Duration(minutes: 1), (_) {
      // not in the background: asking counts the user as using Drives
      AppLifecycleState? state = WidgetsBinding.instance.lifecycleState;
      if (state == null || state == AppLifecycleState.resumed) check();
    });
    if (_lifecycle == null) {
      _lifecycle = AppLifecycleListener(onResume: check);
      PushService().listen(_pushed);
    }
    check();
  }

  /// A push has arrived with Drives on screen
  static void _pushed(String text) {
    check();
    // a group drive invitation, say - but not for a message on the drive
    // being driven, which is shown itself as it arrives
    if (text == 'New group drive message' && GroupDriveService().active) return;
    if (text.isNotEmpty && !_messagePushes.contains(text)) {
      InAppNotice.show(text);
    }
  }

  static Future<void> check() async {
    if (Setup().jwt.isEmpty) {
      count.value = 0;
      invitations.value = 0;
      _known = null;
      return;
    }
    try {
      if (!await getStats()) return;
      String user = Setup().user.email;
      int now = Setup().messageCount;
      // not for what was already waiting, nor on Messages, which shows it
      bool more = _known != null && _knownFor == user && now > _known!;
      _known = now;
      _knownFor = user;
      count.value = now;
      invitations.value = Setup().tripCount;
      if (more && NavigationService().page != 5) {
        InAppNotice.show('You have a new message',
            onView: () => MapService().baseShellController?.selectPage(5));
      }
    } catch (e) {
      // offline - what was last known stands
      developer.log('UnreadMessages: ${e.toString()}', name: 'error');
    }
  }
}

/// child, with the number of unread messages on it when there are any
class UnreadBadge extends StatelessWidget {
  final Widget child;
  const UnreadBadge({super.key, required this.child});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
        valueListenable: UnreadMessages.count,
        child: child,
        builder: (context, count, child) => Badge.count(
          count: count,
          isLabelVisible: count > 0,
          child: child,
        ),
      );
}
