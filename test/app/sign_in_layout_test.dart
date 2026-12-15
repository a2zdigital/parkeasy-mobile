import 'package:app/app/app.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:app/core/widgets/app_logo.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/harness.dart';

/// The sign-in and sign-up steps on different screens, with and without
/// the keyboard. Any overflow fails the test.
void main() {
  const keyboard = 260.0;

  Future<void> start(
    WidgetTester tester,
    Harness h, {
    Size size = const Size(390, 844),
    double textScale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      ProviderScope(overrides: h.overrides, child: const App()),
    );
    await tester.pumpAndSettle();
  }

  Future<void> showKeyboard(WidgetTester tester, {bool open = true}) async {
    tester.view.viewInsets = FakeViewPadding(bottom: open ? keyboard : 0);
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  /// The step works with the keyboard open: its first field can be brought
  /// into view and its main action is on screen.
  Future<void> expectUsable(WidgetTester tester, String action) async {
    expect(tester.takeException(), isNull, reason: action);
    expect(
      find.widgetWithText(PrimaryButton, action).hitTestable(),
      findsOneWidget,
      reason: action,
    );
    final field = find.byType(TextField).first;
    await tester.ensureVisible(field);
    await tester.pumpAndSettle();
    expect(field.hitTestable(), findsOneWidget, reason: action);
  }

  for (final (name, size, scale) in [
    ('a phone', const Size(390, 844), 1.0),
    ('a small phone', const Size(360, 640), 1.0),
    ('the smallest phone with large text', const Size(320, 568), 1.5),
    ('a tablet', const Size(1024, 1366), 1.0),
  ]) {
    testWidgets('phone and code steps with the keyboard open on $name', (
      tester,
    ) async {
      final h = Harness();
      await start(tester, h, size: size, textScale: scale);
      await tap(tester, 'Log in');
      await showKeyboard(tester);
      await expectUsable(tester, 'Send code');

      h.http.respond(200, {
        'data': {'expires_in': 300, 'resend_in': 30},
      });
      await tester.enterText(find.byType(TextField), '9000000001');
      await tap(tester, 'Send code');
      await expectUsable(tester, 'Verify');
      await showKeyboard(tester, open: false);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the name step with the keyboard open on $name', (
      tester,
    ) async {
      final h = Harness(token: validToken())
        ..http.respond(200, {'data': userJson(name: null, complete: false)});
      await start(tester, h, size: size, textScale: scale);
      expect(find.text('Complete your profile'), findsOneWidget);
      expect(find.byType(BackButton), findsNothing);
      await showKeyboard(tester);
      await expectUsable(tester, 'Continue');
    });
  }

  for (final (name, size, scale) in [
    ('the smallest phone with large text', const Size(320, 568), 1.5),
    ('a phone on its side', const Size(812, 375), 1.0),
  ]) {
    testWidgets('both account types can be reached on $name', (tester) async {
      await start(tester, Harness(), size: size, textScale: scale);
      await tap(tester, 'Create account');

      for (final type in ['Parking Owner', 'Customer']) {
        final option = find.text(type);
        await tester.ensureVisible(option);
        await tester.pumpAndSettle();
        await tester.tap(option);
        await tester.pumpAndSettle();
      }
      expect(tester.takeException(), isNull);
      final next = tester.widget<PrimaryButton>(
        find.widgetWithText(PrimaryButton, 'Continue'),
      );
      expect(next.onPressed, isNotNull);
    });
  }

  testWidgets('the mark makes room for the keyboard and comes back', (
    tester,
  ) async {
    await start(tester, Harness());
    await tap(tester, 'Log in');
    expect(find.byType(AppLogo), findsOneWidget);

    await showKeyboard(tester);
    expect(find.byType(AppLogo), findsNothing);
    expect(
      find.text('Sign in or create an account').hitTestable(),
      findsOneWidget,
    );

    await showKeyboard(tester, open: false);
    expect(find.byType(AppLogo), findsOneWidget);
  });

  testWidgets('each step goes back to the one before it', (tester) async {
    await start(tester, Harness());
    await tap(tester, 'Create account');
    await tap(tester, 'Customer');
    await tap(tester, 'Continue');
    expect(find.text('Sign in or create an account'), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.textContaining('How would you like to use'), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Find parking. Park smarter.'), findsOneWidget);
  });
}
