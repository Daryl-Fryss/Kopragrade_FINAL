// Access/privacy UI: buyer request flow, farmer approve/revoke flow, and responsive layout.
// The backend permission rules are covered by backend/tests/test_access.py; these tests make
// sure the screens render the right actions and send the right calls.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kopragrade/core/api_client.dart';
import 'package:kopragrade/models/access.dart';
import 'package:kopragrade/models/app_user.dart';
import 'package:kopragrade/providers/auth_controller.dart';
import 'package:kopragrade/providers/providers.dart';
import 'package:kopragrade/screens/access_screen.dart';
import 'package:kopragrade/services/access_service.dart';
import 'package:kopragrade/services/auth_service.dart';

class _TestAuthController extends AuthController {
  _TestAuthController(this.testUser)
    : super(ApiClient(), AuthService(ApiClient()));

  final AppUser testUser;

  /// Call after the constructor's async saved-login check has finished.
  void signIn() => state = AuthState(user: testUser);
}

class _FakeAccessService extends AccessService {
  _FakeAccessService() : super(ApiClient());

  final List<String> calls = <String>[];
  int? requestedFarmer;
  String? requestedMessage;

  static final _pending = AccessRequestInfo(
    requestId: 1,
    status: 'pending',
    message: 'I would like to buy your copra.',
    requestedAt: DateTime(2026, 11, 16, 9, 30),
    respondedAt: null,
    farmer: const AccessParty(userId: 10, name: 'Juan Farmer'),
    buyer: const AccessParty(
      userId: 20,
      name: 'Maria Buyer',
      email: 'maria@example.com',
      contact: '0917 000 0000',
    ),
  );

  static final _approved = AccessRequestInfo(
    requestId: 1,
    status: 'approved',
    message: 'I would like to buy your copra.',
    requestedAt: DateTime(2026, 11, 16, 9, 30),
    respondedAt: DateTime(2026, 11, 16, 10),
    farmer: const AccessParty(userId: 10, name: 'Juan Farmer'),
    buyer: const AccessParty(
      userId: 20,
      name: 'Maria Buyer',
      email: 'maria@example.com',
      contact: '0917 000 0000',
    ),
  );

  @override
  Future<AccessSummary> summary() async => const AccessSummary(
    pendingIncoming: 1,
    approvedBuyers: 1,
    pendingOutgoing: 1,
    approvedFarmers: 1,
  );

  @override
  Future<FarmerDirectoryPage> farmers({String? query}) async =>
      FarmerDirectoryPage(2, [
        FarmerDirectoryEntry(
          userId: 10,
          name: 'Juan Farmer',
          requestId: 1,
          requestStatus: 'pending',
          requestedAt: DateTime(2026, 11, 16, 9, 30),
        ),
        const FarmerDirectoryEntry(
          userId: 11,
          name: 'Pedro Farmer',
          requestId: null,
          requestStatus: null,
          requestedAt: null,
        ),
      ]);

  @override
  Future<AccessListPage> myRequests() async =>
      AccessListPage(1, [_pending]);

  @override
  Future<AccessListPage> incoming() async => AccessListPage(1, [_pending]);

  @override
  Future<AccessListPage> authorizedBuyers() async =>
      AccessListPage(1, [_approved]);

  @override
  Future<AccessRequestInfo> requestAccess({
    required int farmerId,
    String? message,
  }) async {
    calls.add('request $farmerId');
    requestedFarmer = farmerId;
    requestedMessage = message;
    return _pending;
  }

  @override
  Future<AccessRequestInfo> respond(int requestId, bool approve) async {
    calls.add('respond $requestId $approve');
    return approve ? _approved : _pending;
  }

  @override
  Future<AccessRequestInfo> revoke(int requestId) async {
    calls.add('revoke $requestId');
    return _approved;
  }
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

Future<(_TestAuthController, _FakeAccessService)> _pump(
  WidgetTester tester,
  AppUser user, {
  Size size = const Size(420, 900),
}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final auth = _TestAuthController(user);
  final service = _FakeAccessService();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authProvider.overrideWith((ref) => auth),
        accessServiceProvider.overrideWithValue(service),
      ],
      child: const MaterialApp(home: Scaffold(body: AccessScreen())),
    ),
  );
  // let the controller finish its "is anybody saved?" check, then sign in
  await tester.pumpAndSettle();
  auth.signIn();
  await tester.pumpAndSettle();
  return (auth, service);
}

void main() {
  testWidgets('buyer can browse farmers, see request state and send a request', (
    tester,
  ) async {
    final (_, service) = await _pump(tester, _buyer);

    expect(find.text('Farmer access'), findsOneWidget);
    expect(find.textContaining('Copra records are private'), findsOneWidget);
    expect(find.text('Juan Farmer'), findsOneWidget);
    expect(find.text('Pedro Farmer'), findsOneWidget);
    expect(find.text('Pending'), findsOneWidget); // Juan already asked
    expect(find.widgetWithText(FilledButton, 'Request'), findsOneWidget);

    // The request dialog is a real form and its message reaches the service.
    await tester.tap(find.widgetWithText(FilledButton, 'Request'));
    await tester.pumpAndSettle();
    expect(find.text('Request access from Pedro Farmer?'), findsOneWidget);
    final dialogField = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextField),
    );
    await tester.enterText(dialogField, 'I buy copra every week.');
    await tester.tap(find.widgetWithText(FilledButton, 'Send request'));
    await tester.pumpAndSettle();

    expect(service.calls, contains('request 11'));
    expect(service.requestedMessage, 'I buy copra every week.');

    // The buyer's own outgoing requests are on the second tab.
    await tester.tap(find.text('My requests'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Requested Nov 16, 2026'), findsOneWidget);
    expect(find.text('Pending'), findsOneWidget);
  });

  testWidgets('farmer approves a request and revokes an authorized buyer', (
    tester,
  ) async {
    final (_, service) = await _pump(tester, _farmer);

    expect(find.text('Buyer access'), findsOneWidget);
    expect(find.text('Requests (1)'), findsOneWidget);
    expect(find.text('Maria Buyer'), findsOneWidget);
    expect(find.byType(OutlinedButton), findsOneWidget); // Reject

    // Approving asks for confirmation first.
    await tester.tap(find.widgetWithText(FilledButton, 'Approve'));
    await tester.pumpAndSettle();
    expect(find.text('Approve Maria Buyer?'), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(FilledButton, 'Approve'),
      ),
    );
    await tester.pumpAndSettle();
    expect(service.calls, contains('respond 1 true'));

    // Authorized buyers can be revoked, also behind a confirmation.
    await tester.tap(find.text('Authorized'));
    await tester.pumpAndSettle();
    expect(find.text('maria@example.com'), findsOneWidget);
    expect(find.textContaining('Approved Nov 16, 2026'), findsOneWidget);

    await tester.tap(find.widgetWithText(TextButton, 'Revoke'));
    await tester.pumpAndSettle();
    expect(find.text("Revoke Maria Buyer's access?"), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(FilledButton, 'Revoke'),
      ),
    );
    await tester.pumpAndSettle();
    expect(service.calls, contains('revoke 1'));
  });

  testWidgets('access screens fit a phone and a wide window', (tester) async {
    await _pump(tester, _buyer, size: const Size(360, 740));
    expect(find.text('Farmer access'), findsOneWidget);

    tester.view.physicalSize = const Size(1280, 800);
    await tester.pumpAndSettle();
    expect(find.text('Farmer access'), findsOneWidget);
    expect(find.text('Pedro Farmer'), findsOneWidget);
  });

  testWidgets('farmer access screen fits a phone and a wide window', (
    tester,
  ) async {
    await _pump(tester, _farmer, size: const Size(360, 740));
    expect(find.text('Buyer access'), findsOneWidget);
    expect(find.text('Requests (1)'), findsOneWidget);
    expect(find.text('Maria Buyer'), findsOneWidget);

    tester.view.physicalSize = const Size(1280, 800);
    await tester.pumpAndSettle();
    expect(find.text('Buyer access'), findsOneWidget);
    expect(find.text('Maria Buyer'), findsOneWidget);
  });
}
