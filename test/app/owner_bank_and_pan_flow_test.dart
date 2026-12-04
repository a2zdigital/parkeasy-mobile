import 'package:app/app/app.dart';
import 'package:app/core/widgets/app_buttons.dart';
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
  });

  testWidgets('what the bank could not confirm is said plainly', (
    tester,
  ) async {
    await atBankAccount(tester, account: accountJson('not_found'));
    expect(find.text('Not found'), findsOneWidget);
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
    expect(find.textContaining('Our team will check it'), findsOneWidget);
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

  testWidgets('an applicant adds a PAN by its number alone', (tester) async {
    final h = Harness(token: validToken());
    h.tokens.registrationIntent = 'owner';
    h.http.stubs['/owner/application'] = ownerJson(status: 'pending');
    h.http.stubs['/owner/bank-account'] = {'data': null};
    await start(tester, h);

    // Only the PAN is required.
    expect(find.text('Optional'), findsOneWidget);

    // The bank account is reachable from the application.
    await tester.dragUntilVisible(
      find.text('Bank account'),
      find.byType(Scrollable).first,
      const Offset(0, -200),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bank account'));
    await tester.pumpAndSettle();
    expect(find.text('Save and check'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.dragUntilVisible(
      find.text('Add PAN card'),
      find.byType(Scrollable).first,
      const Offset(0, 200),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add PAN card').first);
    await tester.pumpAndSettle();
    expect(
      find.textContaining('A photo of the PAN card is optional'),
      findsOne,
    );

    final pan = {
      'id': 'd10',
      'type': 'identity',
      'file_name': null,
      'mime_type': null,
      'size_bytes': null,
      'url': null,
      'scan_status': null,
      'created_at': '2026-11-02T04:00:00Z',
      'document_number': 'ABCPE1234F',
      'is_expired': false,
    };
    await tester.enterText(find.byType(TextField).last, 'abcpe1234f');
    h.http.respond(201, {'data': pan});
    h.http.stubs['/owner/application/documents'] = {
      'data': [pan],
    };
    await tester.tap(find.text('Save card'));
    await tester.pumpAndSettle();

    final sent = writes(h).single;
    expect(sent.path, '/owner/application/documents');
    // JSON, no file.
    expect(sent.data, {
      'type': 'identity',
      'identity_kind': 'pan',
      'document_number': 'ABCPE1234F',
    });
    expect(find.textContaining('Your identity cards are saved'), findsOne);
  });
}
