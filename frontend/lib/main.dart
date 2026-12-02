import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/device_notifications.dart';
import 'core/theme.dart';
import 'providers/providers.dart';
import 'screens/home_shell.dart';
import 'screens/login_screen.dart';
import 'screens/splash_screen.dart';
import 'widgets/common.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Phones ask for notification permission on first start. Browsers only allow
  // the prompt after a user action, so the Profile screen offers a button.
  await DeviceNotifications.initialize(requestPermission: !kIsWeb);
  runApp(const ProviderScope(child: KopraGradeApp()));
}

final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();

class KopraGradeApp extends ConsumerWidget {
  const KopraGradeApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // When the user logs out (or the session expires) close any screens still open on top.
    ref.listen(authProvider, (previous, next) {
      if (previous?.user != null && next.user == null) {
        _navigatorKey.currentState?.popUntil((route) => route.isFirst);
      }
    });

    final auth = ref.watch(authProvider);
    final Widget page;
    final String key;
    if (auth.initializing) {
      page = const SplashScreen();
      key = 'splash';
    } else if (auth.user == null) {
      page = const LoginScreen();
      key = 'login';
    } else {
      page = const HomeShell();
      key = 'home';
    }

    return MaterialApp(
      title: 'KopraGrade',
      debugShowCheckedModeBanner: false,
      navigatorKey: _navigatorKey,
      // One messenger for the whole app: notifications survive a screen change
      // (used for example right after a new account was created).
      scaffoldMessengerKey: appMessengerKey,
      theme: buildTheme(),
      home: AnimatedSwitcher(
        duration: const Duration(milliseconds: 420),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.99, end: 1).animate(animation),
            child: child,
          ),
        ),
        child: KeyedSubtree(key: ValueKey(key), child: page),
      ),
    );
  }
}
