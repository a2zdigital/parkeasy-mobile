import 'package:app/app/app.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/harness.dart';

/// The owner's UPI ID, and withdrawing to it.
void main() {
  Future<void> start(WidgetTester tester, Harness h) async {
    h.http.respond(200, {
      'data': userJson(roles: ['customer', 'owner']),
    });
    await tester.pumpWidget(
      ProviderScope(overrides: h.overrides, child: const App()),
    );
    await tester.pumpAndSettle();
  }

  List<RequestOptions> writes(Harness h) =>
      h.http.requests.where((r) => r.method != 'GET').toList();

  Map<String, dynamic> upiJson({
    String status = 'verified',
    bool nameMatches = true,
  }) => {
    'id': '01M4JQZ0UPI00000000000000A',
    'upi_id_masked': 'ra****@okhdfc',
    'status': status,
    'name_at_bank': 'RAVI KUMAR',
    'name_matches': nameMatches,
    'usable_for_payouts': status == 'verified' && nameMatches,
    'checked_at': '2026-11-02T04:00:00Z',
  };

  Harness owner() {
    final h = Harness(token: validToken());
    h.http.stubs['/owner/bookings'] = pageJson(const []);
    h.http.stubs['/owner/earnings'] = earningsJson();
    h.http.stubs['/owner/earnings/entries'] = pageJson(const []);
    h.http.stubs['/owner/payouts'] = pageJson(const []);
    return h;
  }

  Future<void> openUpiId(WidgetTester tester) async {
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('UPI ID'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('UPI ID'));
    await tester.pumpAndSettle();
  }

  testWidgets('an owner adds a UPI ID and sees it checked', (tester) async {
    final h = owner();
    await start(tester, h);
    await openUpiId(tester);
    expect(find.textContaining('we send ₹1 to it'), findsOneWidget);

    // Checked on the phone first: nothing is sent.
    await tester.enterText(find.byType(TextField), 'ravi@1');
    await tester.tap(find.widgetWithText(PrimaryButton, 'Save and check'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a UPI ID like name@bank.'), findsOneWidget);
    expect(writes(h), isEmpty);

    await tester.enterText(find.byType(TextField), 'ravi@okhdfc');
    h.http.respond(200, {'data': upiJson()});
    await tester.tap(find.widgetWithText(PrimaryButton, 'Save and check'));
    await tester.pumpAndSettle();

    final put = writes(h).single;
    expect(put.method, 'PUT');
    expect(put.path, '/owner/upi-id');
    expect(put.data, {'upi_id': 'ravi@okhdfc'});
    expect(find.text('ra****@okhdfc'), findsOneWidget);
    expect(find.text('Verified'), findsOneWidget);
    expect(find.text('Registered to RAVI KUMAR'), findsOneWidget);

    h.http.respond(200, {'data': upiJson(status: 'unavailable')});
    await tester.tap(find.widgetWithText(SecondaryButton, 'Check again'));
    await tester.pumpAndSettle();
    expect(writes(h).last.path, '/owner/upi-id/verify');
    expect(find.text('Not checked yet'), findsOneWidget);
  });

  testWidgets('an unchecked UPI ID can be skipped, or staff asked', (
    tester,
  ) async {
    final h = owner();
    h.http.stubs['/owner/upi-id'] = {
      'data': {
        ...upiJson(status: 'unavailable'),
        'next_retry_at': '2026-11-02T06:30:00Z',
      },
    };
    await start(tester, h);
    await openUpiId(tester);

    // UPI is optional: the way on says so.
    expect(
      find.widgetWithText(PrimaryButton, 'Continue without UPI'),
      findsOneWidget,
    );
    expect(find.textContaining("We'll retry automatically"), findsOneWidget);

    h.http.respond(200, {
      'data': {
        ...upiJson(status: 'unavailable'),
        'manual_review': {'id': 'r1', 'status': 'pending'},
      },
    });
    await tester.ensureVisible(find.text('Ask staff to verify'));
    await tester.tap(find.text('Ask staff to verify'));
    await tester.pumpAndSettle();
    expect(writes(h).single.path, '/owner/upi-id/manual-review');
    expect(
      find.text("Our team is checking it. We'll let you know."),
      findsOneWidget,
    );
  });

  testWidgets('a name that does not match cannot be withdrawn to', (
    tester,
  ) async {
    final h = owner();
    h.http.stubs['/owner/upi-id'] = {'data': upiJson(nameMatches: false)};
    await start(tester, h);
    await openUpiId(tester);

    expect(find.text("Name doesn't match"), findsOneWidget);
    expect(
      find.textContaining("can't be used for withdrawals"),
      findsOneWidget,
    );
  });

  testWidgets('removing asks first, then shows the form', (tester) async {
    final h = owner();
    h.http.stubs['/owner/upi-id'] = {'data': upiJson()};
    await start(tester, h);
    await openUpiId(tester);

    await tester.tap(find.text('Remove UPI ID'));
    await tester.pumpAndSettle();
    expect(find.text('Remove this UPI ID?'), findsOneWidget);
    h.http.stubs['/owner/upi-id'] = {'data': null};
    h.http.respond(204, null);
    await tester.tap(find.text('Remove UPI ID').last);
    await tester.pumpAndSettle();

    expect(writes(h).single.method, 'DELETE');
    expect(find.text('ra****@okhdfc'), findsNothing);
    expect(find.text('Save and check'), findsOneWidget);
  });

  testWidgets('the daily check limit is explained', (tester) async {
    final h = owner();
    await start(tester, h);
    await openUpiId(tester);

    await tester.enterText(find.byType(TextField), 'ravi@okhdfc');
    h.http.respond(429, {
      'error': {
        'code': 'BANK_ACCOUNT_CHECK_LIMIT_REACHED',
        'message': 'Limit.',
      },
    });
    await tester.tap(find.widgetWithText(PrimaryButton, 'Save and check'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('bank account and UPI ID checks count together'),
      findsOneWidget,
    );
  });

  testWidgets('withdraws to a usable UPI ID', (tester) async {
    final h = owner();
    h.http.stubs['/owner/upi-id'] = {'data': upiJson()};
    await start(tester, h);
    await tester.tap(find.text('Earnings'));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(PrimaryButton, 'Withdraw'));
    await tester.pumpAndSettle();
    // No bank account: UPI is the only method, so there is nothing to pick.
    expect(
      find.text('By UPI to ra****@okhdfc, registered to RAVI KUMAR.'),
      findsOneWidget,
    );

    await tester.enterText(find.byType(TextField).first, '100');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        "We'll pay ₹100.00 by UPI to ra****@okhdfc, registered to RAVI KUMAR.",
      ),
      findsOneWidget,
    );

    h.http.respond(201, {
      'data': {
        'id': 'p1',
        'reference': 'PO-ABC123',
        'amount': '100.00',
        'currency': 'INR',
        'method': 'upi',
        'upi_id_masked': 'ra****@okhdfc',
        'destination': {
          'method': 'upi',
          'account_holder': 'RAVI KUMAR',
          'upi_id_masked': 'ra****@okhdfc',
          'verified': true,
        },
        'status': 'pending_review',
        'expected_paid_by': null,
        'created_at': '2026-11-02T04:18:00Z',
      },
    });
    await tester.tap(find.widgetWithText(PrimaryButton, 'Withdraw').last);
    await tester.pumpAndSettle();

    final sent = h.http.requests.lastWhere((r) => r.method == 'POST');
    expect(sent.path, '/owner/payouts');
    expect(sent.data, {'amount': '100.00', 'method': 'upi'});
    expect(find.text('Withdrawal requested'), findsOneWidget);
  });

  testWidgets('a refused UPI destination links to the UPI ID', (tester) async {
    final h = owner();
    h.http.stubs['/owner/upi-id'] = {'data': upiJson()};
    await start(tester, h);
    await tester.tap(find.text('Earnings'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(PrimaryButton, 'Withdraw'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, '100');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    h.http.respond(422, {
      'error': {'code': 'PAYOUT_DESTINATION_NOT_VERIFIED', 'message': 'No.'},
    });
    await tester.tap(find.widgetWithText(PrimaryButton, 'Withdraw').last);
    await tester.pumpAndSettle();

    expect(
      find.textContaining("Your UPI ID can't be used for withdrawals yet"),
      findsOneWidget,
    );
    expect(find.widgetWithText(SecondaryButton, 'UPI ID'), findsOneWidget);
    expect(find.widgetWithText(SecondaryButton, 'Bank account'), findsNothing);
  });
}
