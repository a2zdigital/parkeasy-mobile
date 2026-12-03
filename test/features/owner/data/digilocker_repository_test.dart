import 'dart:convert';

import 'package:app/core/api/api_error_code.dart';
import 'package:app/core/api/api_exception.dart';
import 'package:app/features/owner/data/models/digilocker_check.dart';
import 'package:app/features/owner/data/models/digilocker_start.dart';
import 'package:app/features/owner/data/owner_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fakes.dart';
import '../../../support/harness.dart';

void main() {
  late Harness harness;
  late ProviderContainer container;

  setUp(() {
    harness = Harness(token: validToken());
    container = harness.container();
    addTearDown(container.dispose);
  });

  OwnerRepository repository() => container.read(ownerRepositoryProvider);

  Map<String, dynamic> sentBody() {
    final data = harness.http.last.data;
    return data is String
        ? jsonDecode(data) as Map<String, dynamic>
        : Map<String, dynamic>.from(data as Map);
  }

  Map<String, dynamic> error(String code) => {
    'error': {'code': code, 'message': 'No.', 'details': <String, Object?>{}},
  };

  group('startAadhaarDigilocker', () {
    test('sends the consent and reads a started check', () async {
      harness.http.respond(200, {
        'data': {
          'status': 'started',
          'verification_id': 'v-123',
          'authorize_url': 'https://digilocker.test/authorize?state=abc',
          'expires_at': '2026-11-02T04:15:00+05:30',
          'message': 'Continue in DigiLocker.',
          'something_new': true,
        },
      });

      final start = await repository().startAadhaarDigilocker();

      expect(harness.http.last.method, 'POST');
      expect(harness.http.last.path, '/owner/application/aadhaar-digilocker');
      expect(harness.http.last.headers['Authorization'], 'Bearer token-1');
      expect(sentBody(), {'consent': true});
      expect(start.status, DigilockerStartStatus.started);
      expect(start.verificationId, 'v-123');
      expect(start.authorizeUrl, 'https://digilocker.test/authorize?state=abc');
      expect(start.expiresAt, DateTime.utc(2026, 11, 1, 22, 45));
      expect(start.message, 'Continue in DigiLocker.');
    });

    test(
      'reads an unavailable answer with every optional field null',
      () async {
        harness.http.respond(200, {
          'data': {
            'status': 'unavailable',
            'verification_id': null,
            'authorize_url': null,
            'expires_at': null,
            'message': 'DigiLocker is not available.',
          },
        });

        final start = await repository().startAadhaarDigilocker();

        expect(start.status, DigilockerStartStatus.unavailable);
        expect(start.verificationId, isNull);
        expect(start.authorizeUrl, isNull);
        expect(start.expiresAt, isNull);
      },
    );

    test('an unknown status does not crash', () async {
      harness.http.respond(200, {
        'data': {'status': 'queued'},
      });

      final start = await repository().startAadhaarDigilocker();

      expect(start.status, DigilockerStartStatus.unknown);
      expect(start.message, '');
    });

    test('maps a refusal to its error code', () async {
      harness.http.respond(422, error('VALIDATION_FAILED'));
      await expectLater(
        repository().startAadhaarDigilocker(),
        throwsA(
          isA<ApiException>().having(
            (e) => e.code,
            'code',
            ApiErrorCode.validationFailed,
          ),
        ),
      );

      harness.http.respond(429, error('RATE_LIMITED'));
      await expectLater(
        repository().startAadhaarDigilocker(),
        throwsA(
          isA<ApiException>().having(
            (e) => e.code,
            'code',
            ApiErrorCode.rateLimited,
          ),
        ),
      );
    });
  });

  group('aadhaarDigilockerStatus', () {
    test('asks for the check by its id and reads a verified result', () async {
      harness.http.respond(200, {
        'data': {
          'status': 'verified',
          'aadhaar_last4': '5647',
          'message': 'Verified.',
        },
      });

      final check = await repository().aadhaarDigilockerStatus('v-123');

      expect(harness.http.last.method, 'GET');
      expect(
        harness.http.last.path,
        '/owner/application/aadhaar-digilocker/v-123',
      );
      expect(check.status, DigilockerStatus.verified);
      expect(check.status.isFinal, isTrue);
      expect(check.aadhaarLast4, '5647');
      expect(check.message, 'Verified.');
    });

    test('reads every documented status', () async {
      const statuses = {
        'awaiting': DigilockerStatus.awaiting,
        'verified': DigilockerStatus.verified,
        'not_verified': DigilockerStatus.notVerified,
        'expired': DigilockerStatus.expired,
        'denied': DigilockerStatus.denied,
        'unavailable': DigilockerStatus.unavailable,
      };
      for (final MapEntry(key: wire, value: status) in statuses.entries) {
        harness.http.respond(200, {
          'data': {'status': wire, 'aadhaar_last4': null, 'message': ''},
        });
        final check = await repository().aadhaarDigilockerStatus('v-1');
        expect(check.status, status, reason: wire);
        expect(check.aadhaarLast4, isNull);
      }
    });

    test('an unknown status is neither final nor a result', () async {
      harness.http.respond(200, {
        'data': {'status': 'on_hold'},
      });

      final check = await repository().aadhaarDigilockerStatus('v-1');

      expect(check.status, DigilockerStatus.unknown);
      expect(check.status.isFinal, isFalse);
      expect(DigilockerStatus.awaiting.isFinal, isFalse);
    });

    test('an unknown check is NOT_FOUND', () async {
      harness.http.respond(404, error('NOT_FOUND'));

      await expectLater(
        repository().aadhaarDigilockerStatus('gone'),
        throwsA(
          isA<ApiException>().having(
            (e) => e.code,
            'code',
            ApiErrorCode.notFound,
          ),
        ),
      );
    });
  });
}
