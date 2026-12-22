import 'package:flutter/services.dart';

/// One place for every haptic in the app, matching the blueprint's feedback table.
/// Flutter's HapticFeedback maps to UIImpactFeedbackGenerator on iOS and
/// View.performHapticFeedback on Android, so system "haptics off" is respected.
abstract final class Haptics {
  static bool enabled = true;

  static Future<void> tileTap() => _run(HapticFeedback.selectionClick);
  static Future<void> sliderDetent() => _run(HapticFeedback.lightImpact);
  static Future<void> refinementReady() => _run(HapticFeedback.mediumImpact);
  static Future<void> error() => _run(HapticFeedback.heavyImpact);

  static Future<void> _run(Future<void> Function() f) async {
    if (enabled) await f();
  }
}
