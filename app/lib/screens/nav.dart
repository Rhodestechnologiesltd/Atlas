import 'package:flutter/material.dart';

import '../core/reel_api.dart';
import '../theme.dart';
import '../ui/kit.dart';
import 'pro_screen.dart';

/// Push a screen with a soft fade (the forest stays put underneath).
Future<T?> fadeTo<T>(BuildContext context, Widget screen, {bool replace = false}) {
  final route = PageRouteBuilder<T>(
    transitionDuration: AtMotion.slow,
    reverseTransitionDuration: AtMotion.medium,
    pageBuilder: (_, __, ___) => screen,
    transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: CurvedAnimation(parent: a, curve: AtMotion.curve), child: child),
  );
  return replace ? Navigator.of(context).pushReplacement(route) : Navigator.of(context).push(route);
}

/// Opens the Pro screen. Returns true when the user is Pro afterwards.
Future<bool> goPro(BuildContext context, {String? reason}) async {
  final ok = await Navigator.of(context).push<bool>(
    MaterialPageRoute(fullscreenDialog: true, builder: (_) => ProScreen(reason: reason)),
  );
  return ok ?? false;
}

/// Shows a studio error; opens the Pro screen when the free plan does not cover the request.
Future<void> handleApiError(BuildContext context, Object e) async {
  if (e is ReelApiException && e.needsPro) {
    await goPro(context, reason: e.message);
    return;
  }
  toast(context, '$e'.replaceFirst('Exception: ', ''));
}
