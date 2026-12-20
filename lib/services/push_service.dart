import 'dart:convert';
import '/helpers/log.dart' as developer;
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import '/constants.dart';
import '/models/models.dart';
import 'web_helper.dart';
import 'push_android.dart' if (dart.library.js_interop) 'push_web.dart'
    as platform;

/// Push notifications on this device - a new message or a group drive
/// invitation, even when Drives isn't open. In a browser that's Web Push
/// (push_web.dart); on an Android phone, Firebase Cloud Messaging
/// (push_android.dart).
/// The server keeps each device's subscription and pushes to it.
///
/// They're on unless the user turns them off. A phone (and Android's own
/// question, where it asks one) can turn them on by itself once someone is
/// logged in; a browser only asks when something is clicked, so there
/// they're offered (canOffer).
class PushService {
  static final PushService _instance = PushService._();
  factory PushService() => _instance;
  PushService._();

  // Remembered on this device once the user turns them off
  final FlutterSecureStorage _storage = const FlutterSecureStorage(
    webOptions: WebOptions(dbName: 'MotatekSecure', publicKey: 'Config'),
    iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock),
  );
  static const String _offKey = 'notifications_off';
  Future<void>? _refreshing;

  Future<bool> get _turnedOff async =>
      await _storage.read(key: _offKey) == 'true';

  /// Whether to offer them: not on or turned off, and the browser would ask
  Future<bool> get canOffer async {
    try {
      return Setup().jwt.isNotEmpty &&
          !await _turnedOff &&
          await platform.needsAClick();
    } catch (e) {
      developer.log('Push offer: ${e.toString()}', name: 'error');
      return false;
    }
  }

  /// Calls handle with the text of each push arriving while Drives is on
  /// screen, on a phone
  Future<void> listen(void Function(String text) handle) async {
    try {
      await platform.listen(handle);
    } catch (e) {
      developer.log('Push listen: ${e.toString()}', name: 'error');
    }
  }

  /// Whether this device can have notifications at all
  Future<bool> get supported => platform.supported();

  /// Whether notifications are on for this device
  Future<bool> get enabled async => (await platform.current()) != null;

  /// Turns notifications on - the browser or phone asks the user first.
  /// Returns '' when they're on, otherwise why not, to show the user
  Future<String> enable() async {
    await _storage.delete(key: _offKey);
    if (!await supported) {
      return kIsWeb
          ? "This browser can't show notifications."
          : "This phone can't show notifications.";
    }
    if (Setup().jwt.isEmpty) return 'Log in to get notifications.';
    String key = kIsWeb ? await _serverKey() : ''; // only a browser needs it
    if (kIsWeb && key.isEmpty) {
      return "The Drives server can't send notifications yet.";
    }
    String? subscription;
    try {
      subscription = await platform.subscribe(key);
    } catch (e) {
      developer.log('Push subscribe failed: ${e.toString()}', name: 'error');
    }
    if (subscription == null) {
      return kIsWeb
          ? "Notifications are blocked for Drives - they can be allowed in the browser's settings for this site."
          : "Notifications are blocked for Drives - they can be allowed in the phone's Settings, under Apps, Drives.";
    }
    return await _send(subscription, 'subscribe')
        ? ''
        : "Couldn't reach the Drives server - please try again.";
  }

  /// Turns notifications off for this device
  Future<void> disable() async {
    await _storage.write(key: _offKey, value: 'true');
    String? subscription = await platform.unsubscribe();
    if (subscription != null && Setup().jwt.isNotEmpty) {
      await _send(subscription, 'unsubscribe');
    }
  }

  /// After logging in, or starting: this device's notifications go to the
  /// user logged in now (and the server has the subscription as it is now) -
  /// turning them on first, unless the user has turned them off
  Future<void> refresh() =>
      // one at a time: Android won't take its question being asked twice
      _refreshing ??= _refresh().whenComplete(() => _refreshing = null);

  Future<void> _refresh() async {
    if (Setup().jwt.isEmpty) return;
    try {
      String? subscription = await platform.current();
      if (subscription != null) {
        await _send(subscription, 'subscribe');
      } else if (!await _turnedOff && await platform.turnOnByItself()) {
        await enable();
      }
    } catch (e) {
      developer.log('Push refresh: ${e.toString()}', name: 'error');
    }
  }

  Future<String> _serverKey() async {
    try {
      http.Response response =
          await getWebData(uri: Uri.parse('$urlPush/key'), secure: false);
      if (response.statusCode == 200) return jsonDecode(response.body)['key'];
    } catch (e) {
      developer.log('Push key: ${e.toString()}', name: 'error');
    }
    return '';
  }

  Future<bool> _send(String subscription, String action) async {
    try {
      http.Response response = await postWebData(
          uri: Uri.parse('$urlPush/$action'),
          body: jsonEncode({'subscription': jsonDecode(subscription)}));
      return response.statusCode == 200;
    } catch (e) {
      developer.log('Push $action: ${e.toString()}', name: 'error');
      return false;
    }
  }
}
