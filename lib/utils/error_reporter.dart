import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';

/// Sends crashes and caught errors to Firebase Crashlytics in release builds.
class ErrorReporter {
  static bool _enabled = false;

  /// Call once, after Firebase.initializeApp succeeds.
  static Future<void> init() async {
    final crashlytics = FirebaseCrashlytics.instance;
    // Debug builds don't report, so testing doesn't flood the dashboard.
    await crashlytics.setCrashlyticsCollectionEnabled(!kDebugMode);
    _enabled = true;

    FlutterError.onError = (details) {
      FlutterError.presentError(details);
      crashlytics.recordFlutterFatalError(details);
    };
    PlatformDispatcher.instance.onError = (error, stack) {
      crashlytics.recordError(error, stack, fatal: true);
      return true;
    };
  }

  /// Records an error the app recovered from (shows as non-fatal).
  static void report(Object error, StackTrace? stack,
      {required String reason}) {
    debugPrint('$reason: $error');
    if (!_enabled) return;
    FirebaseCrashlytics.instance.recordError(error, stack, reason: reason);
  }
}
