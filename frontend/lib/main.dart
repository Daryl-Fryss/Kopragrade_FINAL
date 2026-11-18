import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/theme.dart';
import 'providers/providers.dart';
import 'screens/home_shell.dart';
import 'screens/login_screen.dart';
import 'widgets/common.dart';

void main() {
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
    final Widget home;
    if (auth.initializing) {
      home = const Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CopraArtwork(size: 76),
              SizedBox(height: KopraSpace.lg),
              SizedBox(
                height: 24,
                width: 24,
                child: CircularProgressIndicator(strokeWidth: 2.4),
              ),
              SizedBox(height: KopraSpace.md),
              Text('Loading KopraGrade…'),
            ],
          ),
        ),
      );
    } else if (auth.user == null) {
      home = const LoginScreen();
    } else {
      home = const HomeShell();
    }

    return MaterialApp(
      title: 'KopraGrade',
      debugShowCheckedModeBanner: false,
      navigatorKey: _navigatorKey,
      // One messenger for the whole app: notifications survive a screen change
      // (used for example right after a new account was created).
      scaffoldMessengerKey: appMessengerKey,
      theme: buildTheme(),
      home: home,
    );
  }
}
