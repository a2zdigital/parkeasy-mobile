import 'dart:async';

import 'package:app/core/providers.dart';
import 'package:app/features/owner/state/aadhaar_digilocker_notifier.dart';
import 'package:app/features/owner/state/bank_account_notifier.dart';
import 'package:app/features/owner/state/gst_registration_notifier.dart';
import 'package:app/features/owner/state/upi_id_notifier.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fakes.dart';
import '../../../support/harness.dart';

/// The owner's paid provider checks: bank account, UPI ID, GSTIN and
/// DigiLocker. Each sends an idempotency key, keeps it for a retry after a
/// lost answer, and sends nothing more while a request is in flight.
void main() {
  late Harness harness;
  late ProviderContainer container;
  var keys = 0;

  List<String?> keysTo(String path) => [
    for (final r in harness.http.requests)
      if (r.path == path && r.method != 'GET')
        r.headers['Idempotency-Key'] as String?,
  ];

  final account = {
    'id': '01M4JQZ0BANK0000000000000A',
    'account_holder_name': 'Asha Rao',
    'account_number_masked': 'XXXXXX6789',
    'ifsc': 'HDFC0001234',
    'status': 'verified',
    'name_at_bank': 'ASHA RAO',
    'checked_at': '2026-11-02T04:00:00Z',
  };
  final upi = {
    'id': '01M4JQZ0UPI00000000000000A',
    'upi_id_masked': 'ra****@okhdfc',
    'status': 'verified',
    'name_at_bank': 'RAVI KUMAR',
    'name_matches': true,
    'usable_for_payouts': true,
    'checked_at': '2026-11-02T04:00:00Z',
  };
  final gst = {
    'id': 'g1',
    'gstin': '29ABCPE1234F1Z5',
    'state_code': '29',
    'status': 'verified',
  };

  setUp(() {
    keys = 0;
    harness = Harness(token: validToken());
    container = ProviderContainer(
      overrides: [
        ...harness.overrides,
        idempotencyKeyFactoryProvider.overrideWithValue(() => 'key-${++keys}'),
      ],
    );
    addTearDown(container.dispose);
  });

  group('bank account', () {
    const path = '/owner/bank-account';

    Future<BankAccountNotifier> ready() async {
      harness.http.stubs[path] = {'data': null};
      container.listen(bankAccountProvider, (_, _) {});
      await container.read(bankAccountProvider.future);
      return container.read(bankAccountProvider.notifier);
    }

    Future<bool> save(BankAccountNotifier notifier) => notifier.save(
      holderName: 'Asha Rao',
      accountNumber: '123456789',
      accountNumberConfirmation: '123456789',
      ifsc: 'hdfc0001234',
    );

    test('a retry after a lost answer reuses the key', () async {
      final notifier = await ready();
      harness.http
        ..fail(DioExceptionType.connectionError)
        ..respond(200, {'data': account});
      expect(await save(notifier), isFalse);
      expect(await save(notifier), isTrue);
      harness.http.respond(200, {'data': account});
      expect(await save(notifier), isTrue);
      expect(keysTo(path), ['key-1', 'key-1', 'key-2']);
    });

    test('a double tap sends one request', () async {
      final notifier = await ready();
      final release = Completer<void>();
      harness.http.respondLater(200, {'data': account}, release: release);
      final first = save(notifier);
      expect(await save(notifier), isFalse);
      release.complete();
      expect(await first, isTrue);
      expect(keysTo(path), hasLength(1));
    });
  });

  group('UPI ID', () {
    Future<UpiIdNotifier> ready() async {
      harness.http.stubs['/owner/upi-id'] = {'data': upi};
      container.listen(upiIdProvider, (_, _) {});
      await container.read(upiIdProvider.future);
      return container.read(upiIdProvider.notifier);
    }

    test('save and verify each send a key; a retry reuses it', () async {
      final notifier = await ready();
      harness.http
        ..respond(503, apiError('SERVICE_UNAVAILABLE'))
        ..respond(200, {'data': upi})
        ..respond(200, {'data': upi});
      await notifier.save('ravi@okhdfc');
      await notifier.save('ravi@okhdfc');
      await notifier.verify();
      expect(keysTo('/owner/upi-id'), ['key-1', 'key-1']);
      expect(keysTo('/owner/upi-id/verify'), ['key-2']);
    });

    test('a check in progress is retried once with the same key', () async {
      final notifier = await ready();
      harness.http
        ..respond(409, apiError('PROVIDER_CHECK_IN_PROGRESS'))
        ..respond(200, {'data': upi});
      expect(await notifier.verify(), isTrue);
      expect(keysTo('/owner/upi-id/verify'), ['key-1', 'key-1']);
      expect(harness.retryWaits, [const Duration(seconds: 5)]);
    });

    test('a double tap sends one request', () async {
      final notifier = await ready();
      final release = Completer<void>();
      harness.http.respondLater(200, {'data': upi}, release: release);
      final first = notifier.verify();
      expect(await notifier.verify(), isFalse);
      release.complete();
      await first;
      expect(keysTo('/owner/upi-id/verify'), hasLength(1));
    });
  });

  group('GST registration', () {
    const path = '/owner/gst-registrations';

    test('sends a key, reused on a retry; a double tap sends one', () async {
      final notifier = container.read(addGstRegistrationProvider.notifier);
      container.listen(addGstRegistrationProvider, (_, _) {});
      harness.http.fail(DioExceptionType.connectionError);
      await expectLater(notifier.add('29ABCPE1234F1Z5'), throwsA(anything));

      final release = Completer<void>();
      harness.http.respondLater(201, {'data': gst}, release: release);
      final first = notifier.add('29ABCPE1234F1Z5');
      expect(await notifier.add('29ABCPE1234F1Z5'), isNull);
      release.complete();
      expect(await first, isNotNull);
      expect(keysTo(path), ['key-1', 'key-1']);
    });
  });

  group('DigiLocker', () {
    const path = '/owner/application/aadhaar-digilocker';

    test('the start sends a key; a double tap sends one request', () async {
      container.listen(aadhaarDigilockerProvider, (_, _) {});
      final notifier = container.read(aadhaarDigilockerProvider.notifier)
        ..setConsent(true);
      final release = Completer<void>();
      harness.http.respondLater(200, {
        'data': {'status': 'unavailable'},
      }, release: release);
      final first = notifier.start();
      await notifier.start();
      release.complete();
      await first;
      await harness.http.idle();
      expect(keysTo(path), ['key-1']);
    });
  });
}
