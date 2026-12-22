import 'package:app/core/api/api_error_code.dart';
import 'package:app/features/owner/data/models/owner_bank_account.dart';
import 'package:app/features/owner/data/models/owner_check_review.dart';
import 'package:app/features/owner/data/models/owner_upi_id.dart';
import 'package:app/features/owner/state/bank_account_notifier.dart';
import 'package:app/features/owner/state/upi_id_notifier.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fakes.dart';
import '../../../support/harness.dart';

Map<String, dynamic> accountJson({
  String status = 'unavailable',
  Map<String, Object?> extra = const {},
}) => {
  'id': '01M4JQZ0BANK0000000000000A',
  'account_holder_name': 'Asha Rao',
  'account_number_masked': 'XXXXXX6789',
  'ifsc': 'HDFC0001234',
  'status': status,
  'name_at_bank': null,
  'checked_at': '2026-11-02T04:00:00Z',
  ...extra,
};

Map<String, dynamic> upiJson({Map<String, Object?> extra = const {}}) => {
  'id': '01M4JQZ0UPI00000000000000A',
  'upi_id_masked': 'ra****@okhdfc',
  'status': 'unavailable',
  'checked_at': '2026-11-02T04:00:00Z',
  ...extra,
};

const review = {
  'id': 'r1',
  'status': 'rejected',
  'requested_by': 'owner',
  'requested_at': '2026-11-02T04:10:00Z',
  'decided_at': '2026-11-02T05:10:00Z',
  'reason': 'Name differs.',
};

void main() {
  group('models', () {
    test('a bank account reads who verified it, the retry and the review', () {
      final account = OwnerBankAccount.fromJson(
        accountJson(
          extra: {
            'verified_by': 'staff',
            'usable_for_payouts': true,
            'retry_attempts': 2,
            'next_retry_at': '2026-11-02T06:30:00Z',
            'last_check_error': 'Provider timeout',
            'manual_review': review,
          },
        ),
      );

      expect(account.verifiedBy, VerifiedBy.staff);
      expect(account.usableForPayouts, isTrue);
      expect(account.retryAttempts, 2);
      expect(account.nextRetryAt, DateTime.utc(2026, 11, 2, 6, 30));
      expect(account.lastCheckError, 'Provider timeout');
      expect(account.manualReview?.status, ReviewStatus.rejected);
      expect(account.manualReview?.reason, 'Name differs.');
      expect(account.manualReview?.decidedAt, DateTime.utc(2026, 11, 2, 5, 10));
    });

    test('an older answer without the new fields still reads', () {
      final account = OwnerBankAccount.fromJson(accountJson());
      expect(account.verifiedBy, isNull);
      expect(account.usableForPayouts, isFalse);
      expect(account.manualReview, isNull);

      final upi = OwnerUpiId.fromJson(
        upiJson(
          extra: {
            'verified_by': 'someone_new',
            'manual_review': {'id': 'r2', 'status': 'escalated'},
          },
        ),
      );
      expect(upi.verifiedBy, VerifiedBy.unknown);
      expect(upi.manualReview?.status, ReviewStatus.unknown);
    });
  });

  group('asking staff', () {
    late Harness harness;
    late ProviderContainer container;

    setUp(() {
      harness = Harness(token: validToken());
      container = harness.container();
      addTearDown(container.dispose);
    });

    test('for the bank account: success keeps the answer', () async {
      harness.http.stubs['/owner/bank-account'] = {'data': accountJson()};
      final sub = container.listen(bankAccountProvider, (_, _) {});
      addTearDown(sub.close);
      await container.read(bankAccountProvider.future);

      harness.http.respond(200, {
        'data': accountJson(
          extra: {
            'manual_review': {...review, 'status': 'pending'},
          },
        ),
      });
      final asked = await container
          .read(bankAccountProvider.notifier)
          .askStaff();

      expect(asked, isTrue);
      expect(harness.http.last.method, 'POST');
      expect(harness.http.last.path, '/owner/bank-account/manual-review');
      final state = container.read(bankAccountProvider).requireValue;
      expect(state.account?.manualReview?.status, ReviewStatus.pending);
      expect(state.isAskingStaff, isFalse);
    });

    test('for the bank account: a refusal is kept', () async {
      harness.http.stubs['/owner/bank-account'] = {'data': accountJson()};
      final sub = container.listen(bankAccountProvider, (_, _) {});
      addTearDown(sub.close);
      await container.read(bankAccountProvider.future);

      harness.http.respond(429, apiError('RATE_LIMITED'));
      expect(
        await container.read(bankAccountProvider.notifier).askStaff(),
        isFalse,
      );
      final state = container.read(bankAccountProvider).requireValue;
      expect(state.failure?.code, ApiErrorCode.rateLimited);
      expect(state.account, isNotNull);

      harness.http.respond(404, apiError('BANK_ACCOUNT_NOT_FOUND'));
      await container.read(bankAccountProvider.notifier).askStaff();
      expect(container.read(bankAccountProvider).requireValue.account, isNull);
    });

    test('for the UPI ID: success and refusal', () async {
      harness.http.stubs['/owner/upi-id'] = {'data': upiJson()};
      final sub = container.listen(upiIdProvider, (_, _) {});
      addTearDown(sub.close);
      await container.read(upiIdProvider.future);

      harness.http.respond(409, apiError('OWNER_CHECK_REVIEW_NOT_ALLOWED'));
      expect(await container.read(upiIdProvider.notifier).askStaff(), isFalse);
      expect(
        container.read(upiIdProvider).requireValue.failure?.code,
        ApiErrorCode.ownerCheckReviewNotAllowed,
      );

      harness.http.respond(200, {
        'data': upiJson(
          extra: {
            'manual_review': {'id': 'r1', 'status': 'pending'},
          },
        ),
      });
      expect(await container.read(upiIdProvider.notifier).askStaff(), isTrue);
      expect(harness.http.last.path, '/owner/upi-id/manual-review');
      expect(
        container.read(upiIdProvider).requireValue.upiId?.manualReview?.status,
        ReviewStatus.pending,
      );
    });
  });
}
