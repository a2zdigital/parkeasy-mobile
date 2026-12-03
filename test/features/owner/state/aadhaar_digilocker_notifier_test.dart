import 'package:app/core/api/api_error_code.dart';
import 'package:app/features/owner/state/aadhaar_digilocker_notifier.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fakes.dart';
import '../../../support/harness.dart';

void main() {
  const startPath = '/owner/application/aadhaar-digilocker';
  const statusPath = '$startPath/v-123';
  const authorizeUrl = 'https://digilocker.test/authorize?state=abc';

  late Harness harness;
  late ProviderContainer container;

  AadhaarDigilockerState state() => container.read(aadhaarDigilockerProvider);
  AadhaarDigilockerNotifier notifier() =>
      container.read(aadhaarDigilockerProvider.notifier);
  List<RequestOptions> to(String path) =>
      harness.http.requests.where((r) => r.path == path).toList();

  Map<String, dynamic> started({String? url = authorizeUrl}) => {
    'data': {
      'status': 'started',
      'verification_id': 'v-123',
      'authorize_url': url,
      'expires_at': '2026-11-02T04:15:00Z',
      'message': 'Continue in DigiLocker.',
    },
  };

  Map<String, dynamic> check(String status, {String? last4}) => {
    'data': {'status': status, 'aadhaar_last4': last4, 'message': 'Answer.'},
  };

  setUp(() {
    harness = Harness(token: validToken());
    container = harness.container();
    addTearDown(container.dispose);
    container.listen(aadhaarDigilockerProvider, (_, _) {});
  });

  /// Agrees, starts, and waits until the app stops asking.
  Future<void> startWithConsent() async {
    notifier().setConsent(true);
    await notifier().start();
    await harness.http.idle();
  }

  test('nothing is sent without consent', () async {
    await notifier().start();

    expect(state().stage, DigilockerStage.consent);
    expect(state().consentMissing, isTrue);
    expect(harness.http.requests, isEmpty);
    expect(harness.links.opened, isEmpty);

    notifier().setConsent(true);
    expect(state().consentMissing, isFalse);
  });

  test(
    'starts, opens DigiLocker in the browser, and asks until verified',
    () async {
      harness.http
        ..respond(200, started())
        ..respondTo(statusPath, 200, check('awaiting'))
        ..respondTo(statusPath, 200, check('awaiting'))
        ..respondTo(statusPath, 200, check('verified', last4: '5647'));

      await startWithConsent();

      expect(to(startPath).single.method, 'POST');
      expect(harness.links.opened, [Uri.parse(authorizeUrl)]);
      expect(to(statusPath), hasLength(3));
      expect(harness.digilockerWaits, 2);
      expect(state().stage, DigilockerStage.verified);
      expect(state().aadhaarLast4, '5647');
      expect(state().isFinal, isTrue);
      // The card's status may have changed: the documents are read again.
      expect(to('/owner/application/documents'), isNotEmpty);
    },
  );

  test('every final answer ends the check with its own result', () async {
    const results = {
      'not_verified': DigilockerStage.notVerified,
      'expired': DigilockerStage.expired,
      'denied': DigilockerStage.denied,
      'unavailable': DigilockerStage.unavailable,
    };
    for (final MapEntry(key: wire, value: stage) in results.entries) {
      harness = Harness(token: validToken());
      container = harness.container();
      addTearDown(container.dispose);
      container.listen(aadhaarDigilockerProvider, (_, _) {});
      harness.http
        ..respond(200, started())
        ..respondTo(statusPath, 200, check(wire));

      await startWithConsent();

      expect(state().stage, stage, reason: wire);
      expect(state().aadhaarLast4, isNull);
      expect(
        state().canRetry,
        stage == DigilockerStage.expired || stage == DigilockerStage.denied,
      );
    }
  });

  test(
    'an unavailable service is a result: nothing opens, staff check the card',
    () async {
      harness.http.respond(200, {
        'data': {
          'status': 'unavailable',
          'verification_id': null,
          'authorize_url': null,
          'expires_at': null,
          'message': 'Not available.',
        },
      });

      await startWithConsent();

      expect(state().stage, DigilockerStage.unavailable);
      expect(harness.links.opened, isEmpty);
      expect(to(statusPath), isEmpty);
    },
  );

  test(
    'a started check without an https page is treated as unavailable',
    () async {
      harness.http.respond(200, started(url: 'http://digilocker.test/plain'));

      await startWithConsent();

      expect(state().stage, DigilockerStage.unavailable);
      expect(harness.links.opened, isEmpty);
    },
  );

  test('a refused start shows why and keeps the consent', () async {
    harness.http.respond(429, {
      'error': {'code': 'RATE_LIMITED', 'message': 'Slow down.'},
    });

    await startWithConsent();

    expect(state().stage, DigilockerStage.consent);
    expect(state().failure?.code, ApiErrorCode.rateLimited);
    expect(state().consent, isTrue);
    expect(harness.links.opened, isEmpty);

    // Try again: the failure clears.
    harness.http
      ..respond(200, started())
      ..respondTo(statusPath, 200, check('verified', last4: '5647'));
    await notifier().start();
    await harness.http.idle();
    expect(state().failure, isNull);
    expect(state().stage, DigilockerStage.verified);
  });

  test(
    'when the browser cannot open, says so and opens it again on request',
    () async {
      harness.links.opens = false;
      harness.http
        ..respond(200, started())
        ..stubs[statusPath] = check('awaiting');

      await startWithConsent();
      expect(state().stage, DigilockerStage.waiting);
      expect(state().openFailed, isTrue);

      harness.links.opens = true;
      await notifier().openDigilocker();
      expect(state().openFailed, isFalse);
      expect(harness.links.opened, hasLength(2));
    },
  );

  test(
    'stops asking after two minutes, and asks again when the app comes back',
    () async {
      harness.http
        ..respond(200, started())
        ..stubs[statusPath] = check('awaiting');

      await startWithConsent();

      expect(state().stage, DigilockerStage.waiting);
      expect(state().isChecking, isFalse);
      expect(to(statusPath), hasLength(AadhaarDigilockerNotifier.pollAttempts));
      expect(
        harness.digilockerWaits,
        AadhaarDigilockerNotifier.pollAttempts - 1,
      );
      expect(
        AadhaarDigilockerNotifier.pollInterval *
            AadhaarDigilockerNotifier.pollAttempts,
        const Duration(minutes: 2),
      );

      // The app is back in the foreground (or "I've finished" is tapped).
      harness.http.stubs[statusPath] = check('verified', last4: '5647');
      notifier().checkNow();
      await harness.http.idle();

      expect(state().stage, DigilockerStage.verified);
      expect(state().aadhaarLast4, '5647');
    },
  );

  test('a lost connection while checking is not an answer', () async {
    harness.http
      ..respond(200, started())
      ..failFor(statusPath, DioExceptionType.connectionError)
      ..respondTo(statusPath, 200, check('verified', last4: '5647'));

    await startWithConsent();

    expect(state().stage, DigilockerStage.verified);
  });

  test('a check the server no longer knows ends as expired', () async {
    harness.http
      ..respond(200, started())
      ..respondTo(statusPath, 404, {
        'error': {'code': 'NOT_FOUND', 'message': 'Unknown.'},
      });

    await startWithConsent();

    expect(state().stage, DigilockerStage.expired);
    expect(state().canRetry, isTrue);
  });

  test('after a refusal in DigiLocker, try again starts a new check', () async {
    harness.http
      ..respond(200, started())
      ..respondTo(statusPath, 200, check('denied'));
    await startWithConsent();
    expect(state().stage, DigilockerStage.denied);

    notifier().retry();
    expect(state().stage, DigilockerStage.consent);
    expect(state().consent, isTrue);

    harness.http
      ..respond(200, started())
      ..respondTo(statusPath, 200, check('verified', last4: '5647'));
    await notifier().start();
    await harness.http.idle();

    expect(to(startPath), hasLength(2));
    expect(harness.links.opened, hasLength(2));
    expect(state().stage, DigilockerStage.verified);
  });

  test('coming back to the app before starting asks nothing', () async {
    notifier().checkNow();
    await harness.http.idle();

    expect(harness.http.requests, isEmpty);
  });
}
