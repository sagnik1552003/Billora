import 'package:billora/core/errors/app_exception.dart';
import 'package:billora/features/auth/data/auth_repository.dart';
import 'package:billora/features/auth/presentation/auth_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fakes.dart';
import '../../helpers/pump_app.dart';

void main() {
  Future<void> pumpAuth(WidgetTester tester, FakeAuthRepository auth) =>
      tester.pumpApp(const AuthScreen(),
          overrides: [authRepositoryProvider.overrideWithValue(auth)]);

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text));
    await tester.tap(find.text(text));
    await tester.pump();
    await tester.pump();
  }

  Future<void> fill(WidgetTester tester, String email, String password) async {
    await tester.enterText(find.byType(TextFormField).at(0), email);
    await tester.enterText(find.byType(TextFormField).at(1), password);
  }

  testWidgets('signs in with a trimmed email', (tester) async {
    final auth = FakeAuthRepository();
    await pumpAuth(tester, auth);
    await fill(tester, ' asha@shop.in ', 'secret1');
    await tapText(tester, 'Sign in');
    expect(auth.currentUser?.email, 'asha@shop.in');
  });

  testWidgets('invalid input is caught before any request', (tester) async {
    final auth = FakeAuthRepository();
    await pumpAuth(tester, auth);
    await fill(tester, 'not-an-email', '');
    await tapText(tester, 'Sign in');
    expect(find.text('Enter a valid email address'), findsOneWidget);
    expect(find.text('Password is required'), findsOneWidget);
    expect(auth.currentUser, isNull);
  });

  testWidgets('a rejected sign-in explains why', (tester) async {
    final auth = FakeAuthRepository()
      ..failNext = const ServerException('Wrong email or password.');
    await pumpAuth(tester, auth);
    await fill(tester, 'asha@shop.in', 'wrong');
    await tapText(tester, 'Sign in');
    expect(find.text('Wrong email or password.'), findsOneWidget);
  });

  testWidgets('creating an account that needs confirmation returns to sign in',
      (tester) async {
    await pumpAuth(tester, FakeAuthRepository(confirmsByEmail: true));
    await tapText(tester, 'New here? Create an account');
    await fill(tester, 'asha@shop.in', 'secret1');
    await tapText(tester, 'Create account');
    expect(find.textContaining('Check asha@shop.in'), findsOneWidget);
    expect(find.text('Sign in'), findsOneWidget);
  });
}
