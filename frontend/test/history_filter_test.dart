// The Gradings filter bar now includes a real search field plus the existing
// grade and date filters. This test drives the screen with a fake service so it
// also proves the search query reaches the API.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

class _RecordingGradingService extends GradingService {
  _RecordingGradingService() : super(ApiClient());

  String? lastQuery;

  @override
  Future<HistoryPage> history({
    String? scope,
    String? grade,
    String? q,
    DateTime? from,
    DateTime? to,
    int limit = 20,
    int offset = 0,
  }) async {
    lastQuery = q;
    return const HistoryPage(0, []);
  }
}

const _buyer = AppUser(
  id: 20,
  username: 'maria',
  name: 'Maria Buyer',
  email: 'maria@example.com',
  role: 'buyer',
);

Future<_RecordingGradingService> _pump(
  WidgetTester tester, {
  Size size = const Size(1440, 900),
}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final auth = _TestAuthController(_buyer);
  final grading = _RecordingGradingService();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authProvider.overrideWith((ref) => auth),
        accessServiceProvider.overrideWithValue(_EmptyAccessService()),
        gradingServiceProvider.overrideWithValue(grading),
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

  await tester.tap(find.text('Gradings'));
  await tester.pumpAndSettle();
  return grading;
}

void main() {
  testWidgets('gradings shows search, grade and date filters', (tester) async {
    await _pump(tester);

    expect(find.text('My copra scans'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('All grades'), findsOneWidget);
    expect(find.text('Any date'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('search is debounced, sent to history and cleared', (tester) async {
    final grading = await _pump(tester, size: const Size(360, 740));

    await tester.enterText(find.byType(TextField), 'ABC');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(grading.lastQuery, 'ABC');

    expect(find.widgetWithText(TextButton, 'Clear filters'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Clear filters'));
    await tester.pumpAndSettle();

    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller?.text, isEmpty);
    expect(grading.lastQuery, isNull);
    expect(tester.takeException(), isNull);
  });
}
