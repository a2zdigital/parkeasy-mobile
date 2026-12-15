import 'package:app/app/app.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:app/features/owner/data/models/gst_registration.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/harness.dart';

/// The owner's bank account, and a PAN given by its number alone.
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

  /// A tall screen, so the whole checklist is built.
  void tall(WidgetTester tester) {
    tester.view.physicalSize = const Size(1170, 4000);
    addTearDown(tester.view.resetPhysicalSize);
  }

  Future<Harness> atChecklist(WidgetTester tester) async {
    tall(tester);
    final h = Harness(token: validToken());
    h.tokens.registrationIntent = 'owner';
    h.http.stubs['/owner/application'] = ownerJson(status: 'pending');
    await start(tester, h);
    expect(find.text('Finish setting up'), findsOneWidget);
    return h;
  }

  Map<String, dynamic> panJson({String? status, String? message}) => {
    'id': 'd10',
    'type': 'identity',
    'file_name': null,
    'mime_type': null,
    'size_bytes': null,
    'url': null,
    'scan_status': null,
    'created_at': '2026-11-02T04:00:00Z',
    // The API masks a PAN.
    'document_number': 'XXXXXX234F',
    'is_expired': false,
    'identity_verification': {'status': status, 'message': message},
  };

  testWidgets('a PAN that could not be checked shows it will be retried', (
    tester,
  ) async {
    final h = await atChecklist(tester);
    // Without the flags in the list's meta, only the number is asked.
    expect(find.text('Name as printed on your PAN'), findsNothing);
    expect(find.text('Date of birth'), findsNothing);

    await tester.enterText(find.byType(TextField).first, 'abcpe1234f');
    h.http.respond(201, {'data': panJson(status: 'unavailable')});
    h.http.stubs['/owner/application/documents'] = {
      'data': [panJson(status: 'unavailable')],
    };
    await tester.tap(find.text('Check PAN'));
    await tester.pumpAndSettle();

    final sent = writes(h).single;
    expect(sent.path, '/owner/application/documents');
    // JSON, no file.
    expect(sent.data, {
      'type': 'identity',
      'identity_kind': 'pan',
      'document_number': 'ABCPE1234F',
    });
    // The masked PAN is shown as sent, never as missing.
    expect(find.text('Number: XXXXXX234F'), findsOneWidget);
    expect(
      find.text(
        "We could not check it right now; we'll try again automatically.",
      ),
      findsOneWidget,
    );
    expect(find.textContaining('staff'), findsNothing);
    // The bank account is still to do.
    expect(find.text('Finish the steps above'), findsOneWidget);
  });

  testWidgets('a refused PAN says why and can be sent again', (tester) async {
    final h = await atChecklist(tester);

    // The API's own words about the number go under the field.
    await tester.enterText(find.byType(TextField).first, 'ABCPE1234F');
    h.http.respond(422, {
      'error': {
        'code': 'VALIDATION_FAILED',
        'message': 'Invalid.',
        'details': {
          'document_number': ['Please verify your PAN.'],
        },
      },
    });
    await tester.tap(find.text('Check PAN'));
    await tester.pumpAndSettle();
    expect(find.text('Please verify your PAN.'), findsOneWidget);

    final refused = panJson(
      status: 'not_verified',
      message: 'The name on this PAN does not match.',
    );
    h.http.respond(201, {'data': refused});
    h.http.stubs['/owner/application/documents'] = {
      'data': [refused],
    };
    await tester.tap(find.text('Check PAN'));
    await tester.pumpAndSettle();

    expect(find.text('The name on this PAN does not match.'), findsOneWidget);
    expect(find.text('Needs a fix'), findsOneWidget);
    // The bottom button points to the step to fix, and the form is there.
    expect(find.widgetWithText(PrimaryButton, 'Correct your PAN'), findsOne);
    expect(find.text('Check PAN'), findsOneWidget);
  });

  testWidgets('a verified PAN and bank account wait for approval', (
    tester,
  ) async {
    tall(tester);
    final h = Harness(token: validToken());
    h.tokens.registrationIntent = 'owner';
    h.http.stubs['/owner/application'] = ownerJson(status: 'pending');
    h.http.stubs['/owner/application/documents'] = {
      'data': [panJson(status: 'verified')],
    };
    h.http.stubs['/owner/bank-account'] = {'data': accountJson('verified')};
    await start(tester, h);

    expect(find.text('Your PAN is verified.'), findsOneWidget);
    expect(find.text('done'), findsNWidgets(2));
    expect(find.text('Waiting for approval…'), findsOneWidget);
  });

  testWidgets('the bank account opens from the checklist', (tester) async {
    await atChecklist(tester);
    await tester.tap(find.text('Add bank account'));
    await tester.pumpAndSettle();
    expect(find.text('Save and check'), findsOneWidget);
  });

  testWidgets("the API's words about an Aadhaar number are shown as sent", (
    tester,
  ) async {
    final h = await atChecklist(tester);
    await tester.tap(find.text('Optional — you can skip these'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add Aadhaar card'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).last, '234123412346');
    h.files.next = pickedFile('aadhaar.jpg');
    await tester.tap(find.text('Choose a photo or PDF of the card'));
    await tester.pumpAndSettle();
    h.http.respond(422, {
      'error': {
        'code': 'VALIDATION_FAILED',
        'message': 'Invalid.',
        'details': {
          'document_number': ['This Aadhaar number fails the Aadhaar check.'],
        },
      },
    });
    await tester.tap(find.text('Save card'));
    await tester.pumpAndSettle();

    expect(
      find.text('This Aadhaar number fails the Aadhaar check.'),
      findsOneWidget,
    );
  });

  testWidgets('the PAN is checked with the name on it and the date of birth', (
    tester,
  ) async {
    tall(tester);
    final h = Harness(token: validToken());
    h.tokens.registrationIntent = 'owner';
    h.http.stubs['/owner/application'] = ownerJson(status: 'pending');
    h.http.stubs['/owner/application/documents'] = {
      'data': <Object?>[],
      'meta': {
        'identity': {
          'pan_needs_date_of_birth': true,
          'pan_asks_name_on_pan': true,
        },
      },
    };
    await start(tester, h);

    // The name is the account's to start with.
    final name = find.widgetWithText(TextField, 'Asha');
    expect(name, findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'ABCPE1234F');

    // Nothing is sent without a date of birth.
    await tester.tap(find.text('Check PAN'));
    await tester.pumpAndSettle();
    expect(
      find.text('Choose the date of birth printed on your PAN.'),
      findsOne,
    );
    expect(writes(h), isEmpty);

    await tester.enterText(name, 'ASHA RAO');
    await tester.tap(find.text('Choose date'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('15'));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    // A field the API refuses is explained under that field.
    h.http.respond(422, {
      'error': {
        'code': 'VALIDATION_FAILED',
        'message': 'Invalid.',
        'details': {
          'name_on_pan': ['Enter the name exactly as on the PAN.'],
        },
      },
    });
    await tester.tap(find.text('Check PAN'));
    await tester.pumpAndSettle();
    final sent = writes(h).single;
    final body = sent.data as Map;
    expect(body['document_number'], 'ABCPE1234F');
    expect(body['name_on_pan'], 'ASHA RAO');
    expect(body['date_of_birth'], matches(RegExp(r'^\d{4}-\d{2}-15$')));
    expect(find.text('Enter the name exactly as on the PAN.'), findsOneWidget);

    final refused = panJson(
      status: 'not_verified',
      message: 'The name on this PAN does not match your account.',
    );
    h.http.respond(201, {'data': refused});
    h.http.stubs['/owner/application/documents'] = {
      'data': [refused],
    };
    await tester.tap(find.text('Check PAN'));
    await tester.pumpAndSettle();
    expect(
      find.text('The name on this PAN does not match your account.'),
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

    Future<Harness> atGst(WidgetTester tester) async {
      final h = await atChecklist(tester);
      await tester.tap(find.text('Optional — you can skip these'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Check GSTIN'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('GST registration (optional)'), findsOneWidget);
      // Optional: it never holds the steps back (the button is unchanged).
      expect(find.text('Finish the steps above'), findsOneWidget);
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
