import 'package:flutter/foundation.dart';

/// Logs errors the app recovered from. Nothing leaves the device.
class ErrorReporter {
  static void report(Object error, StackTrace? stack,
      {required String reason}) {
    debugPrint('$reason: $error');
    if (stack != null) debugPrint('$stack');
  }
}
