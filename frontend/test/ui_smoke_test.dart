// Presentation smoke tests for the shared shell and authentication frame:
// both roles get the right navigation, and the layouts hold up on phone and desktop widths.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kopragrade/core/api_client.dart';
import 'package:kopragrade/core/theme.dart';
import 'package:kopragrade/main.dart';
import 'package:kopragrade/models/access.dart';
import 'package:kopragrade/models/app_user.dart';
import 'package:kopragrade/providers/auth_controller.dart';
import 'package:kopragrade/providers/providers.dart';
import 'package:kopragrade/screens/home_shell.dart';
import 'package:kopragrade/services/auth_service.dart';

class _TestAuthController extends AuthController {
  _TestAuthController(this.testUser)
    : super(ApiClient(), AuthService(ApiClient()));

  final AppUser testUser;

  void signIn() => state = AuthState(user: testUser);
}

const _farmer = AppUser(
  id: 10,
  username: 'juan',
  name: 'Juan Farmer',
  email: 'juan@example.com',
  role: 'farmer',
);

const _buyer = AppUser(
  id: 20,
  username: 'maria',
  name: 'Maria Buyer',
  email: 'maria@example.com',
  role: 'buyer',
);

void _size(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _pumpApp(WidgetTester tester, Size size) async {
  SharedPreferences.setMockInitialValues({});
  _size(tester, size);
  await tester.pumpWidget(const ProviderScope(child: KopraGradeApp()));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('sign-in stays usable on a phone and a wide window', (
    tester,
  ) async {
    await _pumpApp(tester, const Size(360, 740));
    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.text('Sign in'), findsOneWidget);

    tester.view.physicalSize = const Size(1280, 800);
    await tester.pumpAndSettle();
    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.text('Sign in'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('registration keeps all fields on both layouts', (tester) async {
    await _pumpApp(tester, const Size(360, 640));
    await tester.ensureVisible(find.text('Create an account'));
    await tester.tap(find.text('Create an account'));
    await tester.pumpAndSettle();

    expect(find.text('Join KopraGrade'), findsOneWidget);
    expect(find.byType(TextFormField), findsNWidgets(4));
    expect(tester.takeException(), isNull);

    tester.view.physicalSize = const Size(1280, 800);
    await tester.pumpAndSettle();
    expect(find.text('Join KopraGrade'), findsOneWidget);
    expect(find.byType(TextFormField), findsNWidgets(4));
    expect(tester.takeException(), isNull);
  });

  testWidgets('farmer navigation switches between phone and desktop shells', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    _size(tester, const Size(360, 740));

    final auth = _TestAuthController(_farmer);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith((ref) => auth),
          accessSummaryProvider.overrideWith(
            (ref) async => const AccessSummary(pendingIncoming: 1),
          ),
        ],
        child: MaterialApp(theme: buildTheme(), home: const HomeShell()),
      ),
    );
    await tester.pumpAndSettle();
    auth.signIn();
    await tester.pumpAndSettle();

    expect(find.byType(NavigationBar), findsOneWidget);
    for (final label in ['Grade', 'Access', 'History', 'Profile']) {
      expect(find.text(label), findsWidgets);
    }

    tester.view.physicalSize = const Size(1280, 800);
    await tester.pumpAndSettle();
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.text('History'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('buyer navigation includes private scanning and separate gradings', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    _size(tester, const Size(360, 740));

    final auth = _TestAuthController(_buyer);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith((ref) => auth),
          accessSummaryProvider.overrideWith(
            (ref) async => const AccessSummary(),
          ),
        ],
        child: MaterialApp(theme: buildTheme(), home: const HomeShell()),
      ),
    );
    await tester.pumpAndSettle();
    auth.signIn();
    await tester.pumpAndSettle();

    expect(find.byType(NavigationBar), findsOneWidget);
    for (final label in ['Scan', 'Farmers', 'Gradings', 'Profile']) {
      expect(find.text(label), findsWidgets);
    }

    tester.view.physicalSize = const Size(1280, 800);
    await tester.pumpAndSettle();
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.text('Scan'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
