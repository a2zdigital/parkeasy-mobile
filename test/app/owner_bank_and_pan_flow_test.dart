import 'package:app/app/app.dart';
import 'package:app/app/routes.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:app/features/owner/data/models/gst_registration.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../support/fakes.dart';
import '../support/harness.dart';

/// The owner's bank account, and GST, on their own screens.
void main() {
  Future<void> start(
    WidgetTester tester,
    Harness h, {
    List<String> roles = const ['customer'],
  }) async {
    h.http.respond(200, {'data': userJson(roles: roles)});
    await tester.pumpWidget(
      ProviderScope(overrides: h.overrides, child: const App()),
    );
    await tester.pumpAndSettle();
  }

  List<RequestOptions> writes(Harness h) =>
      h.http.requests.where((r) => r.method != 'GET').toList();

  Map<String, dynamic> accountJson(
    String status, {
    String? nameAtBank = 'ASHA RAO',
  }) => {
    'id': '01M4JQZ0BANK0000000000000A',
    'account_holder_name': 'Asha Rao',
    'account_number_masked': 'XXXXXX6789',
    'ifsc': 'HDFC0001234',
    'status': status,
    'name_at_bank': nameAtBank,
    'checked_at': '2026-11-02T04:00:00Z',
  };

  Future<void> fill(WidgetTester tester, String label, String value) async {
    final field = find.descendant(
      of: find.bySemanticsLabel(label),
      matching: find.byType(TextField),
    );
    await tester.ensureVisible(field);
    await tester.enterText(field, value);
  }

  Future<Harness> atBankAccount(WidgetTester tester, {Object? account}) async {
    final h = Harness(token: validToken());
    h.http.stubs['/owner/bookings'] = pageJson(const []);
    h.http.stubs['/owner/bank-account'] = {'data': account};
    await start(tester, h, roles: ['customer', 'owner']);
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Bank account'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bank account'));
    await tester.pumpAndSettle();
    return h;
  }

  Future<void> fillForm(
    WidgetTester tester, {
    String again = '123456789',
  }) async {
    await fill(tester, "Account holder's name", 'Asha Rao');
    await fill(tester, 'Account number', '1234 5678 9');
    await fill(tester, 'Account number again', again);
    await fill(tester, 'IFSC', 'hdfc0001234');
  }

  testWidgets('an owner gives a bank account and the bank confirms it', (
    tester,
  ) async {
    final h = await atBankAccount(tester);
    expect(find.textContaining('no money is moved'), findsOneWidget);

    // Checked on the phone first: nothing is sent.
    await fillForm(tester, again: '123456780');
    await tester.tap(find.widgetWithText(PrimaryButton, 'Save and check'));
    await tester.pumpAndSettle();
    expect(find.text("The two account numbers don't match."), findsOneWidget);
    expect(writes(h), isEmpty);

    await fill(tester, 'Account number again', '123456789');
    h.http.respond(200, {'data': accountJson('verified')});
    await tester.tap(find.widgetWithText(PrimaryButton, 'Save and check'));
    await tester.pumpAndSettle();

    final put = writes(h).single;
    expect(put.method, 'PUT');
    expect(put.path, '/owner/bank-account');
    expect(put.data, {
      'account_holder_name': 'Asha Rao',
      'account_number': '123456789',
      'account_number_confirmation': '123456789',
      'ifsc': 'HDFC0001234',
    });
    expect(find.text('Verified'), findsOneWidget);
    expect(find.text('XXXXXX6789 · HDFC0001234'), findsOneWidget);
    expect(
      find.text('Your bank confirmed this account, in the name ASHA RAO.'),
      findsOneWidget,
    );
    // Verified: the form is gone, until the owner asks to change it.
    expect(find.text('Save and check'), findsNothing);
    expect(find.widgetWithText(PrimaryButton, 'Continue'), findsOneWidget);
    await tester.tap(find.text('Change account'));
    await tester.pumpAndSettle();
    expect(find.text('Save and check'), findsOneWidget);
  });

  testWidgets('a verified account on file opens on its result', (tester) async {
    await atBankAccount(tester, account: accountJson('verified'));
    expect(find.text('Verified'), findsOneWidget);
    expect(find.text('Save and check'), findsNothing);
    await tester.tap(find.widgetWithText(PrimaryButton, 'Continue'));
    await tester.pumpAndSettle();
    expect(
      find.text('Bank account'),
      findsOneWidget,
      reason: 'back on Profile',
    );
  });

  testWidgets('what the bank could not confirm is said plainly', (
    tester,
  ) async {
    await atBankAccount(tester, account: accountJson('not_found'));
    expect(find.text('Not found'), findsOneWidget);
    // Not found: the form stays, to correct it.
    expect(find.text('Save and check'), findsOneWidget);
    expect(
      find.textContaining('Your bank has no account with this number'),
      findsOneWidget,
    );
  });

  testWidgets('a check that could not be made waits for a person', (
    tester,
  ) async {
    await atBankAccount(
      tester,
      account: accountJson('unavailable', nameAtBank: null),
    );
    expect(find.text('Not checked yet'), findsOneWidget);
    expect(find.textContaining("We'll check again automatically"), findsOne);
    // Done for now: no form, and the way on.
    expect(find.text('Save and check'), findsNothing);
    expect(find.widgetWithText(PrimaryButton, 'Continue'), findsOneWidget);
  });

  testWidgets('an unavailable check retries by itself, or staff are asked', (
    tester,
  ) async {
    final h = await atBankAccount(
      tester,
      account: {
        ...accountJson('unavailable', nameAtBank: null),
        'retry_attempts': 2,
        'next_retry_at': '2026-11-02T06:30:00Z',
        'last_check_error': 'Provider timeout',
      },
    );
    expect(
      find.text("We'll retry automatically (next try at Mon 2 Nov, 12:00 PM)."),
      findsOneWidget,
    );

    h.http.respond(200, {
      'data': {
        ...accountJson('unavailable', nameAtBank: null),
        'manual_review': {
          'id': 'r1',
          'status': 'pending',
          'requested_by': 'owner',
          'requested_at': '2026-11-02T04:10:00Z',
          'decided_at': null,
          'reason': null,
        },
      },
    });
    await tester.ensureVisible(find.text('Ask staff to verify'));
    await tester.tap(find.text('Ask staff to verify'));
    await tester.pumpAndSettle();

    expect(writes(h).single.method, 'POST');
    expect(writes(h).single.path, '/owner/bank-account/manual-review');
    expect(find.textContaining('Our team is checking it'), findsOneWidget);
    expect(find.text('Ask staff to verify'), findsNothing);
  });

  testWidgets('staff verification and a rejection are shown', (tester) async {
    await atBankAccount(
      tester,
      account: {
        ...accountJson('unavailable', nameAtBank: null),
        'manual_review': {
          'id': 'r1',
          'status': 'rejected',
          'requested_at': '2026-11-02T04:10:00Z',
          'decided_at': '2026-11-02T05:10:00Z',
          'reason': 'The passbook name differs.',
        },
      },
    );
    expect(
      find.text("Our team couldn't confirm it: The passbook name differs."),
      findsOneWidget,
    );
    expect(find.text('Ask staff to check again'), findsOneWidget);
  });

  testWidgets('an account our team verified says so', (tester) async {
    await atBankAccount(
      tester,
      account: {
        ...accountJson('verified'),
        'verified_by': 'staff',
        'usable_for_payouts': true,
      },
    );
    expect(find.text('Verified by our team'), findsOneWidget);
    expect(find.text('Ask staff to verify'), findsNothing);
  });

  testWidgets('a review that is not allowed is explained', (tester) async {
    final h = await atBankAccount(
      tester,
      account: accountJson('unavailable', nameAtBank: null),
    );
    h.http.respond(409, apiError('OWNER_CHECK_REVIEW_NOT_ALLOWED'));
    await tester.ensureVisible(find.text('Ask staff to verify'));
    await tester.tap(find.text('Ask staff to verify'));
    await tester.pumpAndSettle();
    expect(find.textContaining("Our team can't be asked"), findsOneWidget);
  });

  testWidgets('too many accounts checked today is explained', (tester) async {
    final h = await atBankAccount(tester);
    await fillForm(tester);
    h.http.respond(429, apiError('BANK_ACCOUNT_CHECK_LIMIT_REACHED'));
    await tester.tap(find.widgetWithText(PrimaryButton, 'Save and check'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('checked as many bank accounts as you can today'),
      findsOneWidget,
    );
  });

  group('GST, optional', () {
    final gstin = '29ABCPE1234F1Z${gstinCheckCharacter('29ABCPE1234F1Z')}';

    Map<String, dynamic> gstJson(
      String status, {
      String? reason,
      String? legalName,
    }) => {
      'id': 'g1',
      'gstin': gstin,
      'legal_name': null,
      'state_code': '29',
      'status': status,
      'rejection_reason': reason,
      'service_status': 'active',
      'service_legal_name': legalName,
      'name_matches': status == 'verified',
    };

    /// The GST screen, which an applicant can open as well as an owner.
    Future<Harness> atGst(WidgetTester tester) async {
      final h = Harness(token: validToken());
      h.tokens.registrationIntent = 'owner';
      h.http.stubs['/owner/application'] = ownerJson(status: 'pending');
      h.http.stubs['/owner/gst-registrations'] = {'data': <Object?>[]};
      await start(tester, h);
      GoRouter.of(
        tester.element(find.byType(Scaffold).first),
      ).go(Routes.ownerGst);
      await tester.pumpAndSettle();
      expect(find.text('Check GSTIN'), findsOneWidget);
      return h;
    }

    testWidgets('an applicant sends only the GSTIN and sees it verified', (
      tester,
    ) async {
      final h = await atGst(tester);
      final verified = gstJson('verified', legalName: 'ASHA PARKING LLP');
      h.http.respond(201, {'data': verified});
      h.http.stubs['/owner/gst-registrations'] = {
        'data': [verified],
      };
      await tester.enterText(find.byType(TextField).last, gstin.toLowerCase());
      await tester.tap(find.text('Check GSTIN'));
      await tester.pumpAndSettle();

      final sent = writes(h).single;
      expect(sent.path, '/owner/gst-registrations');
      expect(sent.data, {'gstin': gstin});
      expect(find.text('Verified: ASHA PARKING LLP'), findsOneWidget);
      expect(find.text('Check GSTIN'), findsNothing);
      expect(find.text("Add another state's GSTIN"), findsOneWidget);
    });

    testWidgets('a rejected GSTIN shows why and can be sent again', (
      tester,
    ) async {
      final h = await atGst(tester);
      final rejected = gstJson(
        'rejected',
        reason: 'This GSTIN is cancelled in the GST records.',
      );
      h.http.respond(201, {'data': rejected});
      h.http.stubs['/owner/gst-registrations'] = {
        'data': [rejected],
      };
      await tester.enterText(find.byType(TextField).last, gstin);
      await tester.tap(find.text('Check GSTIN'));
      await tester.pumpAndSettle();

      expect(
        find.text('This GSTIN is cancelled in the GST records.'),
        findsOneWidget,
      );
      expect(find.text('Check GSTIN'), findsOneWidget);

      // A field the API refuses is explained under the field.
      h.http.respond(422, {
        'error': {
          'code': 'VALIDATION_FAILED',
          'message': 'Invalid.',
          'details': {
            'gstin': ['This GSTIN is already registered.'],
          },
        },
      });
      await tester.ensureVisible(find.text('Check GSTIN'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, gstin);
      await tester.tap(find.text('Check GSTIN'));
      await tester.pumpAndSettle();
      expect(writes(h).last.path, '/owner/gst-registrations');
      expect(find.text('This GSTIN is already registered.'), findsOneWidget);
    });

    testWidgets('a GSTIN not checked yet lets the owner carry on', (
      tester,
    ) async {
      final h = await atGst(tester);
      final pending = gstJson('pending');
      h.http.respond(201, {'data': pending});
      h.http.stubs['/owner/gst-registrations'] = {
        'data': [pending],
      };
      await tester.enterText(find.byType(TextField).last, gstin);
      await tester.tap(find.text('Check GSTIN'));
      await tester.pumpAndSettle();
      expect(find.text("We'll check it again; you can carry on."), findsOne);
    });
  });
}
