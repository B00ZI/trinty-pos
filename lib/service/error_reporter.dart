import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import '../theme/app_colors.dart';

/// P42: nothing fails silently.
///
/// Any uncaught error — framework (build/layout) or async (a button handler
/// that threw) — is shown to the shop as a short French message instead of
/// the button "doing nothing", and is written to the console in debug
/// builds only (P49: release/tablet builds log nothing).
class ErrorReporter {
  ErrorReporter(this._messengerKey);

  final GlobalKey<ScaffoldMessengerState> _messengerKey;
  DateTime _lastShown = DateTime.fromMillisecondsSinceEpoch(0);

  /// Shows the message and returns true — or false when the rate limit
  /// swallows it (an error loop must not flood the shop screen).
  bool report(Object error, [StackTrace? stack]) {
    if (kDebugMode) {
      debugPrint('=== Uncaught error ===\n$error\n${stack ?? StackTrace.current}');
    }
    final now = DateTime.now();
    // An action failing in a loop must not flood the screen with messages:
    // one message per few seconds is enough to see it happening.
    if (now.difference(_lastShown) < const Duration(seconds: 4)) return false;
    _lastShown = now;
    _showMessage();
    return true;
  }

  void _showMessage() {
    void show() {
      _messengerKey.currentState?.showSnackBar(SnackBar(
        content: const Text('Une erreur est survenue — réessayez'),
        backgroundColor: AppColors.danger,
        duration: const Duration(seconds: 4),
      ));
    }

    // report() runs from FlutterError.onError — which fires DURING build or
    // layout. ScaffoldMessenger then throws "The showSnackBar() method cannot
    // be called during build", replacing the original error with this one
    // (seen on the Suppléments sheet, 2026-10-24). Defer to the next frame
    // whenever we're inside a frame.
    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.idle) {
      show();
    } else {
      SchedulerBinding.instance.addPostFrameCallback((_) => show());
      SchedulerBinding.instance.scheduleFrame();
    }
  }
}
