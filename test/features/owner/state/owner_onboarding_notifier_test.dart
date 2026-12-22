import 'package:app/core/api/api_error_code.dart';
import 'package:app/features/owner/data/models/owner_onboarding.dart';
import 'package:app/features/owner/state/facility_setup_notifiers.dart';
import 'package:app/features/owner/state/owner_onboarding_notifier.dart';
import 'package:app/features/parking_lot/data/models/gate_type.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fakes.dart';
import '../../../support/harness.dart';
import '../../../support/owner_onboarding.dart';

void main() {
  late Harness harness;
  late ProviderContainer container;

  setUp(() {
    harness = Harness(token: validToken());
    container = harness.container();
    addTearDown(container.dispose);
  });

  const input = OwnerOnboardingInput(
    fullName: 'Asha Rao',
    pan: 'ABCPE1234F',
    accountNumber: '123456789',
    accountNumberConfirmation: '123456789',
    ifsc: 'HDFC0001234',
  );

  group('OwnerOnboardingNotifier', () {
    Future<OwnerOnboardingNotifier> open() async {
      container.listen(ownerOnboardingProvider, (_, _) {});
      await harness.http.idle();
      return container.read(ownerOnboardingProvider.notifier);
    }

    OwnerOnboardingState state() =>
        container.read(ownerOnboardingProvider).value!;

    test('no application yet: an empty form, nothing else read', () async {
      harness.http.respond(404, apiError('OWNER_PROFILE_NOT_FOUND'));
      await open();
      expect(state().prefill.application, isNull);
      expect(harness.http.requests.map((r) => r.path), ['/owner/application']);
    });

    test('an accepted answer is kept, with each field', () async {
      harness.http.respond(404, apiError('OWNER_PROFILE_NOT_FOUND'));
      final notifier = await open();

      harness.http.respond(200, onboardingJson());
      await notifier.submit(input);

      expect(state().result!.canContinue, isTrue);
      expect(state().fieldErrors, isEmpty);
      expect(state().isSubmitting, isFalse);
    });

    test('422 is mapped by field; other refusals are a failure', () async {
      harness.http.respond(404, apiError('OWNER_PROFILE_NOT_FOUND'));
      final notifier = await open();

      harness.http.respond(
        422,
        apiError(
          'VALIDATION_FAILED',
          details: {
            'pan': ['Bad PAN.'],
            'bank_account.account_number': ['Bad number.'],
          },
        ),
      );
      await notifier.submit(input);
      expect(state().fieldErrors, {
        'pan': 'Bad PAN.',
        'bank_account.account_number': 'Bad number.',
      });
      expect(state().failure, isNull);

      notifier.clearFieldError('pan');
      expect(state().fieldErrors.keys, ['bank_account.account_number']);

      harness.http.respond(409, apiError('CONFLICT'));
      await notifier.submit(input);
      expect(state().fieldErrors, isEmpty);
      expect(state().failure, isNotNull);
    });

    test(
      'a retry after a lost answer reuses the key; a new one after',
      () async {
        harness.http.respond(404, apiError('OWNER_PROFILE_NOT_FOUND'));
        final notifier = await open();

        harness.http.respond(503, apiError('SERVICE_UNAVAILABLE'));
        await notifier.submit(input);
        harness.http.respond(200, onboardingJson(status: 'needs_attention'));
        await notifier.submit(input);
        harness.http.respond(200, onboardingJson());
        await notifier.submit(input);

        final keys = [
          for (final request in harness.http.requests)
            if (request.method == 'POST') request.headers['Idempotency-Key'],
        ];
        expect(keys[0], keys[1]);
        expect(keys[2], isNot(keys[1]));
      },
    );
  });

  group('FacilityGatesNotifier', () {
    const lot = '/owner/parking-lots/$facilityId';

    test('a refused removal is kept in the state; the gate stays', () async {
      final gate = {
        'id': 'g1',
        'name': 'Main gate',
        'type': 'entry',
        'latitude': 12.97,
        'longitude': 77.6,
      };
      harness.http.stubs['$lot/gates'] = {
        'data': [gate],
      };
      harness.http.stubs[lot] = facilityJson(status: 'approved');
      container.listen(facilityGatesProvider(facilityId), (_, _) {});
      await harness.http.idle();

      harness.http.respond(409, apiError('PARKING_LOT_INCOMPLETE'));
      await container
          .read(facilityGatesProvider(facilityId).notifier)
          .remove('g1');

      final state = container.read(facilityGatesProvider(facilityId)).value!;
      expect(state.failure!.code, ApiErrorCode.parkingLotIncomplete);
      expect(state.gates.single.type, GateType.entry);
      expect(state.isBusy, isFalse);
    });
  });
}
