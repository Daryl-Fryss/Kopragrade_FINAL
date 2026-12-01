import 'package:flutter/material.dart';

/// The three motion styles used across the app.
///
/// They are deliberately short and subtle: the screen changes, the user does
/// not wait for the animation. Every route is a normal [PageRoute], so the
/// Android back button, the browser back button and `popUntil` keep working.
enum KopraRouteStyle {
  /// A soft fade with a barely-there scale. Used for results and dialogs.
  fade,

  /// A short rise from the bottom. Used for the camera scanner.
  slideUp,

  /// A short slide from the right. Used for registration.
  slideRight,
}

Route<T> kopraPageRoute<T>(
  Widget page, {
  KopraRouteStyle style = KopraRouteStyle.fade,
}) {
  return PageRouteBuilder<T>(
    transitionDuration: const Duration(milliseconds: 300),
    reverseTransitionDuration: const Duration(milliseconds: 240),
    pageBuilder: (context, animation, secondaryAnimation) => page,
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      final faded = FadeTransition(opacity: curved, child: child);
      switch (style) {
        case KopraRouteStyle.slideUp:
          return SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.06),
              end: Offset.zero,
            ).animate(curved),
            child: faded,
          );
        case KopraRouteStyle.slideRight:
          return SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0.08, 0),
              end: Offset.zero,
            ).animate(curved),
            child: faded,
          );
        case KopraRouteStyle.fade:
          return ScaleTransition(
            scale: Tween<double>(begin: 0.985, end: 1).animate(curved),
            child: faded,
          );
      }
    },
  );
}
