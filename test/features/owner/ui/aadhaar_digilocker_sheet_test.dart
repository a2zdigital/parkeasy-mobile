import 'package:app/core/config/app_identity.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/widgets/app_banner.dart';
import 'package:app/features/owner/ui/aadhaar_digilocker_sheet.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fakes.dart';
import '../../../support/harness.dart';

void main() {
  const startPath = '/owner/application/aadhaar-digilocker';
  const statusPath = '$startPath/v-123';
  const authorizeUrl = 'https://digilocker.test/authorize?state=abc';

  Map<String, dynamic> started() => {
    'data': {
      'status': 'started',
      'verification_id': 'v-123',
      'authorize_url': authorizeUrl,
      'expires_at': '2026-11-02T04:15:00Z',
      'message': 'Continue in DigiLocker.',
    },
  };

  Map<String, dynamic> check(String status, {String? last4}) => {
    'data': {'status': status, 'aadhaar_last4': last4, 'message': 'Answer.'},
  };

  /// What the sheet returned when it closed; null while it is open.
  late List<DigilockerSheetResult?> closedWith;

  Future<Harness> openSheet(WidgetTester tester) async {
    closedWith = [];
    final harness = Harness(token: validToken());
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
                onPressed: () async =>
                    closedWith.add(await showAadhaarDigilockerSheet(context)),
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

  // The sheet scrolls on the test's small screen.
  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  /// Agrees and starts; the check then waits for DigiLocker.
  Future<void> startCheck(WidgetTester tester, Harness h) async {
    h.http
      ..respond(200, started())
      ..stubs[statusPath] = check('awaiting');
    await tap(tester, find.byType(Checkbox));
    await tap(tester, find.text('Verify with DigiLocker'));
  }

  testWidgets('the consent says what is shared, with whom, and what is kept', (
    tester,
  ) async {
    final h = await openSheet(tester);

    expect(find.text('Verify your Aadhaar with DigiLocker'), findsOneWidget);
    final consent = tester
        .widget<Text>(
          find.descendant(
            of: find.byType(CheckboxListTile),
            matching: find.byType(Text),
          ),
        )
        .data!;
    expect(consent, contains('DigiLocker, a Government of India service'));
    expect(consent, contains("$appDisplayName's verification partner"));
    expect(consent, contains('KYC'));
    expect(consent, contains('Only the last 4 digits'));

    // Without consent nothing is sent.
    await tap(tester, find.text('Verify with DigiLocker'));
    expect(
      find.text('Please agree before you continue to DigiLocker.'),
      findsOneWidget,
    );
    expect(h.http.requests, isEmpty);
    expect(h.links.opened, isEmpty);

    // "Verify later" closes the sheet.
    await tap(tester, find.text('Verify later'));
    expect(closedWith, [DigilockerSheetResult.later]);
  });

  testWidgets(
    'opens DigiLocker, waits, and shows the verified Aadhaar after "finished"',
    (tester) async {
      final h = await openSheet(tester);
      await startCheck(tester, h);

      expect(h.links.opened, [Uri.parse(authorizeUrl)]);
      expect(find.textContaining('Finish in DigiLocker'), findsOneWidget);
      expect(
        find.textContaining('No answer from DigiLocker yet'),
        findsOneWidget,
      );

      h.http.stubs[statusPath] = check('verified', last4: '5647');
      await tap(tester, find.text("I've finished in DigiLocker"));

      expect(find.text('Aadhaar ending 5647 verified.'), findsOneWidget);
      await tap(tester, find.text('Done'));
      expect(closedWith, [DigilockerSheetResult.done]);
    },
  );

  testWidgets('asks for the result when the app returns to the foreground', (
    tester,
  ) async {
    final h = await openSheet(tester);
    await startCheck(tester, h);
    final asked = h.http.requests.where((r) => r.path == statusPath).length;

    // The owner was in the browser and comes back.
    h.http.stubs[statusPath] = check('not_verified');
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(
      h.http.requests.where((r) => r.path == statusPath).length,
      greaterThan(asked),
    );
    expect(
      find.text(
        'The name on your Aadhaar did not match your account. '
        'Our team will review your card.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('says so when the browser cannot open, and opens it again', (
    tester,
  ) async {
    final h = await openSheet(tester);
    h.links.opens = false;
    await startCheck(tester, h);

    expect(find.textContaining('could not be opened'), findsOneWidget);

    h.links.opens = true;
    await tap(tester, find.text('Open DigiLocker again'));
    expect(h.links.opened, hasLength(2));
    expect(find.textContaining('could not be opened'), findsNothing);
  });

  for (final (status, text, retry) in [
    ('expired', 'The DigiLocker session ran out of time.', true),
    ('denied', 'DigiLocker did not share your Aadhaar details.', true),
    ('unavailable', 'Our team will check your Aadhaar card by hand.', false),
    ('not_verified', 'Our team will review your card.', false),
  ]) {
    testWidgets('shows the $status result', (tester) async {
      final h = await openSheet(tester);
      await startCheck(tester, h);

      h.http.stubs[statusPath] = check(status);
      await tap(tester, find.text("I've finished in DigiLocker"));

      expect(find.textContaining(text), findsOneWidget);
      expect(find.text('Try again'), retry ? findsOneWidget : findsNothing);
      expect(find.text('Done'), retry ? findsNothing : findsOneWidget);
      if (retry) {
        await tap(tester, find.text('Try again'));
        expect(find.byType(CheckboxListTile), findsOneWidget);
      }
    });
  }

  testWidgets('a service that cannot start goes straight to the hand check', (
    tester,
  ) async {
    final h = await openSheet(tester);
    h.http.respond(200, {
      'data': {
        'status': 'unavailable',
        'verification_id': null,
        'authorize_url': null,
        'expires_at': null,
        'message': 'Not available.',
      },
    });
    await tap(tester, find.byType(Checkbox));
    await tap(tester, find.text('Verify with DigiLocker'));

    expect(
      find.textContaining('Our team will check your Aadhaar card by hand.'),
      findsOneWidget,
    );
    expect(h.links.opened, isEmpty);
  });

  testWidgets('a refused start is explained on the consent sheet', (
    tester,
  ) async {
    final h = await openSheet(tester);
    h.http.respond(429, {
      'error': {'code': 'RATE_LIMITED', 'message': 'Slow down.'},
    });
    await tap(tester, find.byType(Checkbox));
    await tap(tester, find.text('Verify with DigiLocker'));

    expect(find.byType(CheckboxListTile), findsOneWidget);
    expect(find.byType(AppBanner), findsOneWidget);
    expect(h.links.opened, isEmpty);
    expect(tester.takeException(), isNull);
  });
}
