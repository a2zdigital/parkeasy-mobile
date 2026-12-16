import 'dart:convert';

import 'package:app/core/api/api_error_code.dart';
import 'package:app/core/api/api_exception.dart';
import 'package:app/features/owner/data/models/owner_onboarding.dart';
import 'package:app/features/owner/data/owner_repository.dart';
import 'package:app/features/parking_lot/data/models/gate_type.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fakes.dart';
import '../../../support/harness.dart';
import '../../../support/owner_onboarding.dart';

void main() {
  const lot = '/owner/parking-lots/$facilityId';
  late Harness harness;
  late ProviderContainer container;

  setUp(() {
    harness = Harness(token: validToken());
    container = harness.container();
    addTearDown(container.dispose);
  });

  OwnerRepository repository() => container.read(ownerRepositoryProvider);

  Object? sentBody() {
    final data = harness.http.last.data;
    return data is String ? jsonDecode(data) : data;
  }

  final gate = {
    'id': 'g1',
    'name': 'Main gate',
    'type': 'entry',
    'latitude': 12.9726,
    'longitude': 77.5956,
    'photo_url': null,
    'sort_order': 0,
  };

  test('owner details are sent at once, with the idempotency key', () async {
    harness.http.respond(200, onboardingJson());
    final result = await repository().submitOnboarding(
      const OwnerOnboardingInput(
        fullName: 'Asha Rao',
        pan: 'ABCPE1234F',
        accountNumber: '123456789',
        accountNumberConfirmation: '123456789',
        ifsc: 'HDFC0001234',
      ),
      idempotencyKey: 'key-1',
    );

    expect(harness.http.last.method, 'POST');
    expect(harness.http.last.path, '/owner/onboarding');
    expect(harness.http.last.headers['Idempotency-Key'], 'key-1');
    expect((sentBody()! as Map)['full_name'], 'Asha Rao');
    expect(result.status, OnboardingStatus.pending);
  });

  test('a refused field comes back as field errors', () async {
    harness.http.respond(
      422,
      apiError(
        'VALIDATION_FAILED',
        details: {
          'bank_account.ifsc': ['Please check the IFSC.'],
        },
      ),
    );
    await expectLater(
      repository().submitOnboarding(
        const OwnerOnboardingInput(
          fullName: 'Asha Rao',
          pan: 'ABCPE1234F',
          accountNumber: '1',
          accountNumberConfirmation: '1',
          ifsc: 'X',
        ),
        idempotencyKey: 'key-1',
      ),
      throwsA(
        isA<ApiException>()
            .having((e) => e.code, 'code', ApiErrorCode.validationFailed)
            .having((e) => e.fieldErrors['bank_account.ifsc'], 'ifsc', [
              'Please check the IFSC.',
            ]),
      ),
    );
  });

  group('gates', () {
    test('lists, adds as JSON, edits only what changed, and removes', () async {
      harness.http.stubs['$lot/gates'] = {
        'data': [gate],
      };
      expect((await repository().gates(facilityId)).single.name, 'Main gate');

      harness.http.respond(201, {'data': gate});
      await repository().addGate(
        facilityId,
        name: 'Main gate',
        type: GateType.entry,
        latitude: 12.9726,
        longitude: 77.5956,
      );
      expect(harness.http.last.path, '$lot/gates');
      expect(sentBody(), {
        'name': 'Main gate',
        'type': 'entry',
        'latitude': 12.9726,
        'longitude': 77.5956,
      });

      harness.http.respond(200, {'data': gate});
      await repository().updateGate(facilityId, 'g1', type: GateType.both);
      expect(harness.http.last.method, 'PATCH');
      expect(harness.http.last.path, '$lot/gates/g1');
      expect(sentBody(), {'type': 'both'});

      harness.http.respond(204, null);
      await repository().deleteGate(facilityId, 'g1');
      expect(harness.http.last.method, 'DELETE');
      expect(harness.http.last.path, '$lot/gates/g1');
    });

    test('a gate with a photo is sent as multipart, with its stamp', () async {
      harness.http.respond(201, {
        'data': {...gate, 'photo_url': 'https://files.test/g1'},
      });
      final added = await repository().addGate(
        facilityId,
        name: 'Main gate',
        type: GateType.exit,
        latitude: 12.9726,
        longitude: 77.5956,
        photo: locatedPhoto('gate.jpg'),
      );
      final form = harness.http.last.data as FormData;
      expect(Map.fromEntries(form.fields), {
        'name': 'Main gate',
        'type': 'exit',
        'latitude': '12.9726',
        'longitude': '77.5956',
        ...locatedPhotoFields('photo_'),
      });
      expect(form.files.single.key, 'photo');
      expect(added.photoUrl, 'https://files.test/g1');

      harness.http.respond(200, {'data': gate});
      await repository().setGatePhoto(facilityId, 'g1', locatedPhoto('g.jpg'));
      expect(harness.http.last.path, '$lot/gates/g1/photo');
      expect(
        Map.fromEntries((harness.http.last.data as FormData).fields),
        locatedPhotoFields(),
      );
      harness.http.respond(204, null);
      await repository().removeGatePhoto(facilityId, 'g1');
      expect(harness.http.last.method, 'DELETE');
      expect(harness.http.last.path, '$lot/gates/g1/photo');
    });

    test('the last gate of a live facility is refused', () async {
      harness.http.respond(409, apiError('PARKING_LOT_INCOMPLETE'));
      await expectLater(
        repository().deleteGate(facilityId, 'g1'),
        throwsA(
          isA<ApiException>().having(
            (e) => e.code,
            'code',
            ApiErrorCode.parkingLotIncomplete,
          ),
        ),
      );
    });
  });

  test('amenity photos are listed, added and removed', () async {
    const path = '$lot/amenities/cctv/photos';
    final photo = {
      'id': 'p1',
      'url': 'https://files.test/p1',
      'sort_order': 0,
      'created_at': '2026-12-15T10:00:00Z',
    };
    harness.http.stubs[path] = {
      'data': [photo],
    };
    expect(
      (await repository().amenityPhotos(facilityId, 'cctv')).single.id,
      'p1',
    );

    harness.http.respond(201, {'data': photo});
    final added = await repository().addAmenityPhoto(
      facilityId,
      'cctv',
      locatedPhoto('cctv.jpg'),
    );
    expect(harness.http.last.path, path);
    final form = harness.http.last.data as FormData;
    expect(form.files.single.key, 'photo');
    expect(Map.fromEntries(form.fields), locatedPhotoFields());
    expect(added.url, 'https://files.test/p1');

    harness.http.respond(204, null);
    await repository().deleteAmenityPhoto(facilityId, 'cctv', 'p1');
    expect(harness.http.last.path, '$path/p1');
  });
}
