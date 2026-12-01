// Redesigned after-login workspace: the Grade, Access, History and Profile
// destinations must lay out cleanly at phone, tablet and desktop widths, with
// no overflow and no horizontal scrolling.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kopragrade/core/api_client.dart';
import 'package:kopragrade/core/theme.dart';
import 'package:kopragrade/models/access.dart';
import 'package:kopragrade/models/app_user.dart';
import 'package:kopragrade/models/grading.dart';
import 'package:kopragrade/providers/auth_controller.dart';
import 'package:kopragrade/providers/providers.dart';
import 'package:kopragrade/screens/home_shell.dart';
import 'package:kopragrade/services/access_service.dart';
import 'package:kopragrade/services/auth_service.dart';
import 'package:kopragrade/services/grading_service.dart';

class _TestAuthController extends AuthController {
  _TestAuthController(this.user) : super(ApiClient(), AuthService(ApiClient()));

  final AppUser user;

  void signIn() => state = AuthState(user: user);
}

class _EmptyAccessService extends AccessService {
  _EmptyAccessService() : super(ApiClient());

  @override
  Future<AccessSummary> summary() async => const AccessSummary();

  @override
  Future<AccessListPage> incoming() async => const AccessListPage(0, []);

  @override
  Future<AccessListPage> authorizedBuyers() async =>
      const AccessListPage(0, []);

  @override
  Future<AccessListPage> myRequests() async => const AccessListPage(0, []);

  @override
  Future<FarmerDirectoryPage> farmers({String? query}) async =>
      const FarmerDirectoryPage(0, []);
}

class _EmptyGradingService extends GradingService {
  _EmptyGradingService() : super(ApiClient());

  @override
  Future<HistoryPage> history({
    String? scope,
    String? grade,
    DateTime? from,
    DateTime? to,
    int limit = 20,
    int offset = 0,
  }) async =>
      const HistoryPage(0, []);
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

Future<void> _pump(
  WidgetTester tester,
  Size size, {
  required VoidCallback onReady,
  AppUser user = _farmer,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final auth = _TestAuthController(user);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authProvider.overrideWith((ref) => auth),
        accessServiceProvider.overrideWithValue(_EmptyAccessService()),
        gradingServiceProvider.overrideWithValue(_EmptyGradingService()),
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
  onReady();
}

Finder _navLabel(String label) => find.descendant(
      of: find.byWidgetPredicate(
        (widget) => widget is NavigationBar || widget is NavigationRail,
      ),
      matching: find.text(label),
    );

void main() {
  testWidgets(
      'farmer dashboard has no overflow at phone, tablet or desktop size', (
    tester,
  ) async {
    await _pump(
      tester,
      const Size(360, 740),
      onReady: () {
        expect(find.text('Grade your copra'), findsOneWidget);
        expect(find.byType(NavigationBar), findsOneWidget);
      },
    );
    expect(tester.takeException(), isNull);

    for (final label in ['Access', 'History', 'Profile', 'Grade']) {
      await tester.tap(_navLabel(label));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'phone $label');
    }

    tester.view.physicalSize = const Size(768, 1024);
    await tester.pumpAndSettle();
    expect(find.text('Grade your copra'), findsOneWidget);
    expect(tester.takeException(), isNull);

    tester.view.physicalSize = const Size(1440, 900);
    await tester.pumpAndSettle();
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.text('Grade your copra'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('buyer scanning, gradings and farmers fit a small phone', (
    tester,
  ) async {
    await _pump(
      tester,
      const Size(360, 640),
      user: _buyer,
      onReady: () {
        expect(find.text('Grade your copra'), findsOneWidget);
        expect(find.byType(NavigationBar), findsOneWidget);
      },
    );
    expect(tester.takeException(), isNull);

    await tester.tap(_navLabel('Gradings'));
    await tester.pumpAndSettle();
    expect(find.text('My copra scans'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(_navLabel('Farmers'));
    await tester.pumpAndSettle();
    expect(find.text('Farmer access'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
