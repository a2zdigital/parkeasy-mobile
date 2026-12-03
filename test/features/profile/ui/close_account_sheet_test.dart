import 'dart:async';

import 'package:app/core/config/app_identity.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:app/features/auth/state/session_controller.dart';
import 'package:app/features/profile/ui/close_account_sheet.dart';
import 'package:app/l10n/l10n.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fakes.dart';
import '../../../support/harness.dart';

void main() {
  Future<Harness> openSheet(
    WidgetTester tester, {
    Map<String, dynamic>? appInfo,
  }) async {
    final harness = Harness(token: validToken());
    if (appInfo != null) harness.http.stubs['/app/info'] = appInfo;
    await tester.pumpWidget(
      ProviderScope(
        overrides: harness.overrides,
        child: MaterialApp(
          theme: AppTheme.light(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showCloseAccountSheet(context),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return harness;
  }

  Finder confirm() => find.widgetWithText(PrimaryButton, 'Delete account');

  // The sheet scrolls on the test's small screen.
  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
  }

  testWidgets('says plainly what closing the account does', (tester) async {
    await openSheet(tester);

    expect(find.text('Delete your account?'), findsOneWidget);
    expect(
      find.text(
        'Your account is closed and you are signed out on every phone.',
      ),
      findsOneWidget,
    );
    expect(find.text('Your name and email are erased.'), findsOneWidget);
    expect(
      find.textContaining('bookings, payments and invoices are kept'),
      findsOneWidget,
    );
    expect(
      find.text(
        "You can't sign up to $appDisplayName again with this phone number "
        'without contacting support.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining("booking that hasn't ended"), findsOneWidget);
    final button = tester.widget<PrimaryButton>(confirm());
    expect(button.isDestructive, isTrue);
  });

  testWidgets('shows how to contact support when the server says', (
    tester,
  ) async {
    await openSheet(
      tester,
      appInfo: {
        'data': {
          'support': {'email': 'help@example.test', 'phone': null},
          'links': <String, Object?>{},
        },
      },
    );
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();

    expect(find.text('To contact support'), findsOneWidget);
    expect(find.text('help@example.test'), findsOneWidget);
    expect(find.byTooltip('Copy email address'), findsOneWidget);
    expect(find.byTooltip('Copy phone number'), findsNothing);
  });

  testWidgets('without a known contact, shows no contact section', (
    tester,
  ) async {
    await openSheet(tester);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();

    expect(find.text('To contact support'), findsNothing);
    expect(find.text('Delete your account?'), findsOneWidget);
  });

  testWidgets('closes the account and confirms it', (tester) async {
    final harness = await openSheet(tester);
    harness.http.respond(204, '');

    await tester.enterText(
      find.byKey(const ValueKey('close-account-reason')).hitTestable().first,
      'Moving city',
    );
    await tap(tester, confirm());
    await tester.pumpAndSettle();

    expect(harness.http.last.method, 'DELETE');
    expect(harness.http.last.path, '/me');
    expect(harness.http.lastBody, {'reason': 'Moving city'});
    expect(harness.tokens.token, isNull);
    expect(find.text('Your account is deleted.'), findsOneWidget);
    expect(find.text('Delete your account?'), findsNothing);
  });

  testWidgets('shows why the account cannot be closed and stays open', (
    tester,
  ) async {
    final harness = await openSheet(tester);
    harness.http.respond(409, {
      'error': {
        'code': 'ACCOUNT_CLOSURE_NOT_ALLOWED',
        'message': 'Owner accounts are closed by support. Contact support.',
      },
    });

    await tap(tester, confirm());
    await tester.pumpAndSettle();

    expect(
      find.text('Owner accounts are closed by support. Contact support.'),
      findsOneWidget,
    );
    expect(find.text('Delete your account?'), findsOneWidget);
    expect(harness.tokens.token, isNotNull);
  });

  testWidgets('other failures use the usual error text', (tester) async {
    final harness = await openSheet(tester);
    harness.http.fail(DioExceptionType.connectionError);

    await tap(tester, confirm());
    await tester.pumpAndSettle();

    final l10n = AppLocalizations.of(
      tester.element(find.text('Delete your account?')),
    );
    expect(find.text(l10n.errorNetwork), findsOneWidget);
    expect(harness.tokens.token, isNotNull);
  });

  testWidgets('"Keep my account" closes the sheet without a request', (
    tester,
  ) async {
    final harness = await openSheet(tester);

    await tap(tester, find.text('Keep my account'));
    await tester.pumpAndSettle();

    expect(find.text('Delete your account?'), findsNothing);
    // Only the support contact was asked for; nothing was closed.
    expect(
      harness.http.requests.where((request) => request.path != '/app/info'),
      isEmpty,
    );
  });

  testWidgets('the button is disabled while the request runs', (tester) async {
    final harness = await openSheet(tester);
    final release = Completer<void>();
    harness.http.respondLater(204, '', release: release);

    await tap(tester, confirm());
    await tester.pump();

    expect(tester.widget<PrimaryButton>(confirm()).onPressed, isNull);
    // Keeps the session controller alive while the request finishes.
    ProviderScope.containerOf(
      tester.element(confirm()),
    ).listen(sessionControllerProvider, (_, _) {});
    release.complete();
    await tester.pumpAndSettle();
  });
}
