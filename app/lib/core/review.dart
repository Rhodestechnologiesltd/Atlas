import 'package:in_app_review/in_app_review.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Asks for a store rating at a happy moment (right after a great result), politely:
/// never before the 2nd finished brew, at most once every 60 days, and never more than 3 times.
/// The stores also cap how often the prompt really appears.
class ReviewPrompt {
  static const _countKey = 'happy_moments', _lastKey = 'review_asked_at', _timesKey = 'review_asked_times';

  static Future<void> happyMoment() async {
    try {
      final p = await SharedPreferences.getInstance();
      final n = (p.getInt(_countKey) ?? 0) + 1;
      await p.setInt(_countKey, n);
      final times = p.getInt(_timesKey) ?? 0;
      final last = DateTime.fromMillisecondsSinceEpoch(p.getInt(_lastKey) ?? 0);
      if (n < 2 || times >= 3 || DateTime.now().difference(last).inDays < 60) return;
      final review = InAppReview.instance;
      if (!await review.isAvailable()) return;
      await p.setInt(_lastKey, DateTime.now().millisecondsSinceEpoch);
      await p.setInt(_timesKey, times + 1);
      await Future<void>.delayed(const Duration(seconds: 2)); // let them enjoy the result first
      await review.requestReview();
    } catch (_) {
      // A review prompt must never get in the way.
    }
  }
}
