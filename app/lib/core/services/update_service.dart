import 'package:flutter/material.dart';
import 'package:in_app_update/in_app_update.dart';

/// Google Play In-App Updates.
///
/// When a newer version of the app has been published on the Play Store and
/// the device's Play Store has picked it up, this prompts the user to update
/// from inside the app — no need to go to the Play Store page manually.
///
/// Two flows are supported:
///  - FLEXIBLE (default): the update downloads in the background while the user
///    keeps working; when ready we show a "Restart to install" bar.
///  - IMMEDIATE (`immediate: true`): a blocking full-screen Play update screen,
///    used for mandatory/critical updates.
///
/// Only works on a build installed from the Play Store (or an internal/closed
/// testing track). On a debug/sideloaded build `checkForUpdate` throws, which
/// we swallow, so nothing breaks in development.
class UpdateService {
  static bool _checkedThisSession = false;

  /// Checks Play for an available update once per app session and starts the
  /// appropriate flow. Safe to call from a screen's initState.
  static Future<void> checkForUpdate(
    BuildContext context, {
    bool immediate = false,
  }) async {
    if (_checkedThisSession) return;
    _checkedThisSession = true;

    try {
      final info = await InAppUpdate.checkForUpdate();
      if (info.updateAvailability != UpdateAvailability.updateAvailable) {
        return;
      }

      if (immediate && info.immediateUpdateAllowed) {
        await InAppUpdate.performImmediateUpdate();
        return;
      }

      if (info.flexibleUpdateAllowed) {
        final result = await InAppUpdate.startFlexibleUpdate();
        if (result == AppUpdateResult.success && context.mounted) {
          _promptInstall(context);
        }
      } else if (info.immediateUpdateAllowed) {
        await InAppUpdate.performImmediateUpdate();
      }
    } catch (_) {
      // No Play Store, offline, debug build, or no update available — ignore.
    }
  }

  /// Flexible update finished downloading in the background: offer to install.
  static void _promptInstall(BuildContext context) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger.showSnackBar(
      SnackBar(
        content: const Text('Update downloaded. Restart the app to install.'),
        duration: const Duration(days: 1),
        action: SnackBarAction(
          label: 'RESTART',
          onPressed: () => InAppUpdate.completeFlexibleUpdate(),
        ),
      ),
    );
  }
}
