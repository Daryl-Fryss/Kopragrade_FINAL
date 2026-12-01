import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kopragrade/core/api_client.dart';
import 'package:kopragrade/core/theme.dart';
import 'package:kopragrade/models/app_user.dart';
import 'package:kopragrade/providers/auth_controller.dart';
import 'package:kopragrade/providers/providers.dart';
import 'package:kopragrade/screens/login_screen.dart';
import 'package:kopragrade/services/auth_service.dart';

class _FakeAuthController extends AuthController {
  _FakeAuthController() : super(ApiClient(), AuthService(ApiClient()));

  @override
  Future<void> login(String email, String password) async {
    state = const AuthState(
      user: AppUser(
        id: 1,
        username: 'juan',
        name: 'Juan Dela Cruz',
        email: 'juan@example.com',
        role: 'farmer',
      ),
    );
  }
}

Future<void> _pumpLogin(WidgetTester tester, {AuthController? auth}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        if (auth != null) authProvider.overrideWith((ref) => auth),
      ],
      child: MaterialApp(theme: buildTheme(), home: const LoginScreen()),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a saved email is restored and the box is ticked', (tester) async {
    SharedPreferences.setMockInitialValues({
      'kopragrade_remember_email': 'saved@example.com',
    });
    await _pumpLogin(tester);

    final fields = tester
        .widgetList<EditableText>(find.byType(EditableText))
        .toList();
    expect(fields.first.controller.text, 'saved@example.com');
    expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isTrue);
  });

  testWidgets('a ticked box saves the email after a successful sign-in', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await _pumpLogin(tester, auth: _FakeAuthController());

    await tester.enterText(
      find.byType(TextFormField).at(0),
      'juan@example.com',
    );
    await tester.enterText(find.byType(TextFormField).at(1), 'password123');
    await tester.tap(find.text('Remember my email'));
    await tester.pump();
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('kopragrade_remember_email'), 'juan@example.com');
  });

  testWidgets('an unticked box clears the saved email', (tester) async {
    SharedPreferences.setMockInitialValues({
      'kopragrade_remember_email': 'old@example.com',
    });
    await _pumpLogin(tester, auth: _FakeAuthController());

    await tester.enterText(
      find.byType(TextFormField).at(0),
      'juan@example.com',
    );
    await tester.enterText(find.byType(TextFormField).at(1), 'password123');
    await tester.tap(find.text('Remember my email'));
    await tester.pump();
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('kopragrade_remember_email'), isNull);
  });
}
