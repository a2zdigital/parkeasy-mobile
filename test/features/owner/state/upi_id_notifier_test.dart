import 'package:app/core/api/api_error_code.dart';
import 'package:app/features/owner/data/models/owner_upi_id.dart';
import 'package:app/features/owner/data/owner_repository.dart';
import 'package:app/features/owner/state/upi_id_notifier.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fakes.dart';
import '../../../support/harness.dart';

Map<String, dynamic> upiJson({
  String status = 'verified',
  String? nameAtBank = 'RAVI KUMAR',
  bool nameMatches = true,
  bool usable = true,
}) => {
  'id': '01M4JQZ0UPI00000000000000A',
  'upi_id_masked': 'ra****@okhdfc',
  'status': status,
  'name_at_bank': nameAtBank,
  'name_matches': nameMatches,
  'usable_for_payouts': usable,
  'checked_at': '2026-11-02T04:00:00Z',
};

void main() {
  group('OwnerUpiId', () {
    test('reads the masked ID, the check and whether it can be paid to', () {
      final upi = OwnerUpiId.fromJson(upiJson());

      expect(upi.upiIdMasked, 'ra****@okhdfc');
      expect(upi.status, UpiIdStatus.verified);
      expect(upi.nameAtBank, 'RAVI KUMAR');
      expect(upi.nameMatches, isTrue);
      expect(upi.usableForPayouts, isTrue);
      expect(upi.checkedAt, DateTime.utc(2026, 11, 2, 4));
    });

    test('a status added later is unknown, and is not usable', () {
      final upi = OwnerUpiId.fromJson(
        upiJson(status: 'something_new', nameAtBank: null)
          ..remove('name_matches')
          ..remove('usable_for_payouts'),
      );

      expect(upi.status, UpiIdStatus.unknown);
      expect(upi.nameMatches, isFalse);
      expect(upi.usableForPayouts, isFalse);
    });

    test('the format matches the API', () {
      expect(UpiIdNotifier.isValid('ravi.kumar-1_2@okhdfcbank'), isTrue);
      expect(UpiIdNotifier.isValid(' ravi@ybl '), isTrue);
      expect(UpiIdNotifier.isValid('r@ybl'), isFalse);
      expect(UpiIdNotifier.isValid('ravi@y'), isFalse);
      expect(UpiIdNotifier.isValid('ravi@ok1'), isFalse);
      expect(UpiIdNotifier.isValid('ravi kumar@ybl'), isFalse);
      expect(UpiIdNotifier.isValid('ravi'), isFalse);
    });
  });

  group('OwnerRepository', () {
    late Harness harness;
    late ProviderContainer container;

    OwnerRepository repository() => container.read(ownerRepositoryProvider);

    setUp(() {
      harness = Harness(token: validToken());
      container = harness.container();
      addTearDown(container.dispose);
    });

    test('none on file is null', () async {
      expect(await repository().upiId(), isNull);
      expect(harness.http.last.path, '/owner/upi-id');
    });

    test('saves, checks again and removes on the documented paths', () async {
      harness.http
        ..respond(200, {'data': upiJson()})
        ..respond(200, {'data': upiJson(status: 'unavailable')})
        ..respond(204, null);

      final saved = await repository().saveUpiId('ravi@okhdfc');
      expect(harness.http.last.method, 'PUT');
      expect(harness.http.last.path, '/owner/upi-id');
      expect(harness.http.lastBody, {'upi_id': 'ravi@okhdfc'});
      expect(saved.status, UpiIdStatus.verified);

      final checked = await repository().verifyUpiId();
      expect(harness.http.last.method, 'POST');
      expect(harness.http.last.path, '/owner/upi-id/verify');
      expect(checked.status, UpiIdStatus.unavailable);

      await repository().removeUpiId();
      expect(harness.http.last.method, 'DELETE');
      expect(harness.http.last.path, '/owner/upi-id');
    });
  });

  group('UpiIdNotifier', () {
    late Harness harness;
    late ProviderContainer container;

    UpiIdState state() => container.read(upiIdProvider).requireValue;
    UpiIdNotifier notifier() => container.read(upiIdProvider.notifier);

    setUp(() async {
      harness = Harness(token: validToken());
      harness.http.stubs['/owner/upi-id'] = {'data': upiJson()};
      container = harness.container();
      addTearDown(container.dispose);
      container.listen(upiIdProvider, (_, _) {});
      await container.read(upiIdProvider.future);
    });

    test(
      'saving sends the trimmed ID and keeps what the check found',
      () async {
        harness.http.respond(200, {
          'data': upiJson(nameMatches: false, usable: false),
        });

        expect(await notifier().save('  ravi@ybl '), isTrue);

        expect(harness.http.lastBody, {'upi_id': 'ravi@ybl'});
        expect(state().upiId?.nameMatches, isFalse);
        expect(state().upiId?.usableForPayouts, isFalse);
        expect(state().failure, isNull);
      },
    );

    for (final code in ['BANK_ACCOUNT_CHECK_LIMIT_REACHED', 'RATE_LIMITED']) {
      test('$code keeps the UPI ID on file and reports why', () async {
        harness.http.respond(429, {
          'error': {'code': code, 'message': 'Slow down.'},
        });

        expect(await notifier().save('ravi@ybl'), isFalse);

        expect(state().failure?.code.wire, code);
        expect(state().upiId?.upiIdMasked, 'ra****@okhdfc');
      });
    }

    test('checking again replaces the result', () async {
      harness.http.respond(200, {'data': upiJson(status: 'not_found')});

      expect(await notifier().verify(), isTrue);

      expect(state().upiId?.status, UpiIdStatus.notFound);
    });

    test('checking one the API no longer has shows none', () async {
      harness.http.respond(404, {
        'error': {'code': 'UPI_ID_NOT_FOUND', 'message': 'None.'},
      });

      expect(await notifier().verify(), isFalse);

      expect(state().upiId, isNull);
      expect(state().failure?.code, ApiErrorCode.upiIdNotFound);
    });

    test('removing leaves none; one already gone counts as removed', () async {
      harness.http.respond(204, null);
      expect(await notifier().remove(), isTrue);
      expect(state().upiId, isNull);

      harness.http.respond(404, {
        'error': {'code': 'UPI_ID_NOT_FOUND', 'message': 'None.'},
      });
      expect(await notifier().remove(), isTrue);
      expect(state().upiId, isNull);
      expect(state().failure, isNull);
    });
  });
}
