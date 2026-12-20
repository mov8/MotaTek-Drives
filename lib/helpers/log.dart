import 'dart:developer' as developer;
import 'package:flutter/foundation.dart';

/// The app's log. Imported "as developer", in place of dart:developer, whose
/// log() never shows in the `flutter run` terminal on the web - so errors that
/// were caught and logged couldn't be seen. While debugging everything is
/// printed, with its [name] in front: '[error] ...'.
void log(String message,
    {String name = '', Object? error, StackTrace? stackTrace}) {
  if (!kDebugMode) {
    developer.log(message, name: name, error: error, stackTrace: stackTrace);
    return;
  }
  debugPrint([
    '${name.isEmpty ? '' : '[$name] '}$message',
    if (error != null) '$error',
    if (stackTrace != null) '$stackTrace',
  ].join('\n'));
}
