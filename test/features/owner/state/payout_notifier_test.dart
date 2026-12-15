import 'package:app/core/api/api_error_code.dart';
import 'package:app/core/money/money.dart';
import 'package:app/features/booking/state/create_booking_notifier.dart';
import 'package:app/features/owner/data/models/owner_payout.dart';
import 'package:app/features/owner/state/payout_notifier.dart';
import 'package:decimal/decimal.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fakes.dart';
import '../../../support/harness.dart';

const payoutId = '01M4JQSZSNAVTVCMS8A7AJ0PAY';

Map<String, dynamic> payoutJson({
  String status = 'pending_review',
  String? utr,
  bool canReport = false,
  Map<String, dynamic>? notReceived,
}) => {
  'id': payoutId,
  'reference': 'PO-K2M5XCN4',
  'amount': '1500.00',
  'currency': 'INR',
  'method': 'bank_transfer',
  'upi_id_masked': null,
  'destination': {
    'method': 'bank_transfer',
    'account_holder': 'Ravi Kumar',
    'account_number_masked': 'XXXX6789',
    'ifsc': 'HDFC0001234',
    'upi_id_masked': null,
    'verified': true,
  },
  'status': status,
  'expected_paid_by': '2026-11-02T06:00:00Z',
  'reviewed_at': null,
  'paid_at': status == 'paid' || status == 'not_received'
      ? '2026-11-02T05:00:00Z'
      : null,
  'utr': utr,
  'failed_at': null,
  'can_report_not_received': canReport,
  'not_received_report_until': status == 'pending_review'
      ? null
      : '2026-11-09T05:00:00Z',
  'not_received': notReceived,
  'created_at': '2026-11-02T04:00:00Z',
};

void main() {
  group('OwnerPayout', () {
    test('reads the destination, promise, UTR and report window', () {
      final payout = OwnerPayout.fromJson(
        payoutJson(status: 'paid', utr: 'HDFCN52026110200001', canReport: true),
      );

      expect(payout.status, PayoutStatus.paid);
      expect(payout.amount, Decimal.parse('1500.00'));
      expect(payout.destination?.accountHolder, 'Ravi Kumar');
      expect(payout.destination?.accountNumberMasked, 'XXXX6789');
      expect(payout.destination?.ifsc, 'HDFC0001234');
      expect(payout.destination?.verified, isTrue);
      expect(payout.expectedPaidBy, DateTime.utc(2026, 11, 2, 6));
      expect(payout.utr, 'HDFCN52026110200001');
      expect(payout.canReportNotReceived, isTrue);
      expect(payout.notReceivedReportUntil, DateTime.utc(2026, 11, 9, 5));
      expect(payout.notReceived, isNull);
    });

    test('reads a not-received report and its resolution', () {
      final payout = OwnerPayout.fromJson(
        payoutJson(
          status: 'not_received',
          notReceived: {
            'reported_at': '2026-11-03T04:00:00Z',
            'note': 'Not in my statement',
            'resolution': 'reversed',
            'resolved_at': '2026-11-03T08:00:00Z',
            'resolution_note': 'Bank returned it',
          },
        ),
      );

      expect(payout.status, PayoutStatus.notReceived);
      final report = payout.notReceived!;
      expect(report.reportedAt, DateTime.utc(2026, 11, 3, 4));
      expect(report.note, 'Not in my statement');
      expect(report.resolution, NotReceivedResolution.reversed);
      expect(report.resolvedAt, DateTime.utc(2026, 11, 3, 8));
      expect(report.resolutionNote, 'Bank returned it');
    });

    test('reads a UPI destination and its registered name', () {
      final payout = OwnerPayout.fromJson({
        ...payoutJson(),
        'method': 'upi',
        'upi_id_masked': 'ra****@okhdfc',
        'destination': {
          'method': 'upi',
          'account_holder': 'RAVI KUMAR',
          'account_number_masked': null,
          'ifsc': null,
          'upi_id_masked': 'ra****@okhdfc',
          'verified': true,
        },
      });

      expect(payout.method, PayoutMethod.upi.wire);
      expect(payout.destination?.upiIdMasked, 'ra****@okhdfc');
      expect(payout.destination?.accountHolder, 'RAVI KUMAR');
      expect(payout.destination?.accountNumberMasked, isNull);
    });

    test('an open report has no resolution; older payloads still parse', () {
      final open = OwnerPayout.fromJson(
        payoutJson(
          status: 'not_received',
          notReceived: {
            'reported_at': '2026-11-03T04:00:00Z',
            'note': null,
            'resolution': null,
            'resolved_at': null,
            'resolution_note': null,
          },
        ),
      );
      expect(open.notReceived?.resolution, isNull);

      final old = OwnerPayout.fromJson({
        'id': payoutId,
        'reference': 'PO-1',
        'amount': '10.00',
        'currency': 'INR',
        'method': 'bank_transfer',
        'status': 'some_new_status',
        'created_at': '2026-11-02T04:00:00Z',
      });
      expect(old.status, PayoutStatus.unknown);
      expect(old.canReportNotReceived, isFalse);
      expect(old.destination, isNull);
    });
  });

  group('withdrawing', () {
    late Harness harness;
    late ProviderContainer container;
    var keys = 0;
    final balance = Money.parse('2000.00', 'INR');

    WithdrawState state() => container.read(withdrawProvider);
    WithdrawNotifier notifier() => container.read(withdrawProvider.notifier);
    List<RequestOptions> posts() => harness.http.requests
        .where((r) => r.method == 'POST' && r.path == '/owner/payouts')
        .toList();

    setUp(() {
      keys = 0;
      harness = Harness(token: validToken());
      container = ProviderContainer(
        overrides: [
          ...harness.overrides,
          idempotencyKeyFactoryProvider.overrideWithValue(
            () => 'key-${++keys}',
          ),
        ],
      );
      addTearDown(container.dispose);
      container.listen(withdrawProvider, (_, _) {});
    });

    test('checks the amount against the balance before sending', () {
      expect(
        WithdrawNotifier.parse('', balance).$2,
        WithdrawAmountProblem.missing,
      );
      expect(
        WithdrawNotifier.parse('0', balance).$2,
        WithdrawAmountProblem.invalid,
      );
      expect(
        WithdrawNotifier.parse('1.234', balance).$2,
        WithdrawAmountProblem.invalid,
      );
      expect(
        WithdrawNotifier.parse('2000.01', balance).$2,
        WithdrawAmountProblem.overBalance,
      );
      expect(
        WithdrawNotifier.parse('1,500', balance).$1,
        Money.parse('1500', 'INR'),
      );
      expect(WithdrawNotifier.parse('2000', balance).$2, isNull);
    });

    test(
      'sends the amount as a string, by bank transfer, with a key',
      () async {
        harness.http.respond(201, {'data': payoutJson()});

        await notifier().submit(Money.parse('1500', 'INR'), note: '  rent ');

        final sent = posts().single;
        expect(sent.headers['Idempotency-Key'], 'key-1');
        expect(harness.http.lastBody, {
          'amount': '1500.00',
          'method': 'bank_transfer',
          'note': 'rent',
        });
        expect(state().created?.expectedPaidBy, DateTime.utc(2026, 11, 2, 6));
      },
    );

    test('sends method upi when the owner picked UPI', () async {
      harness.http.respond(201, {'data': payoutJson()});

      await notifier().submit(
        Money.parse('1500', 'INR'),
        method: PayoutMethod.upi,
      );

      expect(harness.http.lastBody, {'amount': '1500.00', 'method': 'upi'});
    });

    test('a lost answer is retried with the same key', () async {
      harness.http
        ..fail(DioExceptionType.connectionError)
        ..respond(201, {'data': payoutJson()});

      await notifier().submit(Money.parse('1500', 'INR'));
      expect(state().failure?.code, ApiErrorCode.network);
      await notifier().submit(Money.parse('1500', 'INR'));

      expect(posts().map((r) => r.headers['Idempotency-Key']), [
        'key-1',
        'key-1',
      ]);
      expect(state().created, isNotNull);
    });

    for (final (code, status) in [
      ('PAYOUT_DESTINATION_NOT_VERIFIED', 422),
      ('PAYOUT_EXCEEDS_BALANCE', 422),
      ('PAYOUT_ALREADY_OPEN', 409),
    ]) {
      test('$code is reported, and the next attempt has a new key', () async {
        harness.http
          ..respond(status, {
            'error': {'code': code, 'message': 'No.'},
          })
          ..respond(201, {'data': payoutJson()});

        await notifier().submit(Money.parse('1500', 'INR'));
        expect(state().failure?.code.wire, code);
        await notifier().submit(Money.parse('1500', 'INR'));

        expect(posts().map((r) => r.headers['Idempotency-Key']), [
          'key-1',
          'key-2',
        ]);
      });
    }
  });

  group('reporting not received', () {
    late Harness harness;
    late ProviderContainer container;

    NotReceivedState state() =>
        container.read(payoutNotReceivedProvider(payoutId));
    PayoutNotReceivedNotifier notifier() =>
        container.read(payoutNotReceivedProvider(payoutId).notifier);

    setUp(() {
      harness = Harness(token: validToken());
      container = harness.container();
      addTearDown(container.dispose);
      container.listen(payoutNotReceivedProvider(payoutId), (_, _) {});
    });

    test('sends the note and keeps the reported payout', () async {
      harness.http.respond(200, {
        'data': payoutJson(
          status: 'not_received',
          notReceived: {
            'reported_at': '2026-11-03T04:00:00Z',
            'note': 'Missing',
            'resolution': null,
            'resolved_at': null,
            'resolution_note': null,
          },
        ),
      });

      expect(await notifier().report(note: ' Missing '), isTrue);

      expect(harness.http.last.path, '/owner/payouts/$payoutId/not-received');
      expect(harness.http.lastBody, {'note': 'Missing'});
      expect(state().reported?.status, PayoutStatus.notReceived);
    });

    test('a closed window is a failure the screen can explain', () async {
      harness.http.respond(409, {
        'error': {
          'code': 'PAYOUT_NOT_RECEIVED_WINDOW_CLOSED',
          'message': 'Closed.',
        },
      });

      expect(await notifier().report(), isFalse);

      expect(harness.http.lastBody, <String, Object?>{});
      expect(state().failure?.code, ApiErrorCode.payoutNotReceivedWindowClosed);
    });
  });
}
