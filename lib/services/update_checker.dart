import 'package:flutter/foundation.dart';
import 'package:in_app_update/in_app_update.dart';
import 'package:material_ui/material_ui.dart';

/// Asks Google Play whether a newer version is published and, if so, lets
/// the player download it in the background while they keep playing.
///
/// Only works for installs from Google Play; for anything else (debug runs,
/// the APK from the website) Play reports an error, which is ignored.
class UpdateChecker {
  static bool _checked = false;

  /// Call once the home screen is showing. Checks at most once per launch.
  static Future<void> check(BuildContext context) async {
    if (_checked ||
        !kReleaseMode ||
        defaultTargetPlatform != TargetPlatform.android) {
      return;
    }
    _checked = true;

    try {
      final info = await InAppUpdate.checkForUpdate();

      // Downloaded last time but never installed: offer the restart now.
      if (info.installStatus == InstallStatus.downloaded) {
        if (context.mounted) await _offerRestart(context);
        return;
      }
      if (info.updateAvailability != UpdateAvailability.updateAvailable ||
          !info.flexibleUpdateAllowed) {
        return;
      }

      // Play shows its own "Update available" dialog. If the player accepts,
      // the download runs in the background while they keep playing.
      final result = await InAppUpdate.startFlexibleUpdate();
      if (result != AppUpdateResult.success || !context.mounted) return;
      await _offerRestart(context);
    } catch (e) {
      debugPrint('Update check skipped: $e');
    }
  }

  /// Waits until the home screen is on top (never interrupts a round), then
  /// asks to restart into the new version.
  static Future<void> _offerRestart(BuildContext context) async {
    while (context.mounted && !(ModalRoute.of(context)?.isCurrent ?? false)) {
      await Future<void>.delayed(const Duration(seconds: 3));
    }
    if (!context.mounted) return;

    final restart = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Update ready'),
        content: const Text(
            'A new version of Guess It has downloaded. Restart to finish '
            'installing it?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Later'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Restart'),
          ),
        ],
      ),
    );
    if (restart == true) await InAppUpdate.completeFlexibleUpdate();
  }
}
