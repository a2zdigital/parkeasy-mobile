import 'package:app/features/owner/data/models/owner_onboarding.dart';
import 'package:app/features/owner/data/models/owner_parking_lot.dart';
import 'package:app/features/owner/data/models/setup_progress.dart';
import 'package:app/features/owner/data/models/verification_status.dart';
import 'package:app/features/parking_lot/data/models/facility_gate.dart';
import 'package:app/features/parking_lot/data/models/gate_type.dart';
import 'package:app/features/parking_lot/data/models/parking_lot.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/harness.dart';
import '../../../../support/owner_onboarding.dart';

void main() {
  group('OwnerOnboardingResult', () {
    test('reads the status, the application and each field', () {
      final result = OwnerOnboardingResult.fromJson(
        Map<String, dynamic>.from(onboardingJson()['data']! as Map),
      );

      expect(result.status, OnboardingStatus.pending);
      expect(result.canContinue, isTrue);
      expect(result.application.verificationStatus, VerificationStatus.pending);
      final pan = result.resultFor(OnboardingField.pan)!;
      expect(pan.status, FieldCheckStatus.verified);
      expect(pan.messageKey, 'pan.verified');
      expect(pan.message, 'Your PAN is confirmed.');
      expect(
        result.resultFor(OnboardingField.bankAccount)!.status,
        FieldCheckStatus.pending,
      );
      expect(
        result.resultFor(OnboardingField.upiId)!.status,
        FieldCheckStatus.notProvided,
      );
      expect(result.optional.single.isAadhaarDigilocker, isTrue);
    });

    test('needs_attention does not move on; unknown values are tolerated', () {
      final json = Map<String, dynamic>.from(
        onboardingJson(
              status: 'needs_attention',
              fields: [
                fieldJson('pan', 'failed'),
                fieldJson('something_new', 'verified'),
                {'field': 'gstin', 'status': 'later_status'},
              ],
            )['data']!
            as Map,
      );
      final result = OwnerOnboardingResult.fromJson(json);

      expect(result.status, OnboardingStatus.needsAttention);
      expect(result.canContinue, isFalse);
      expect(result.fields[1].field, isNull);
      expect(
        result.resultFor(OnboardingField.gstin)!.status,
        FieldCheckStatus.unknown,
      );
      expect(result.resultFor(OnboardingField.gstin)!.message, isEmpty);
      expect(
        OwnerOnboardingResult.fromJson({...json, 'status': 'new'}).status,
        OnboardingStatus.unknown,
      );
    });

    test('the request sends only what was given, nested as the API wants', () {
      const input = OwnerOnboardingInput(
        fullName: 'Asha Rao',
        pan: 'ABCPE1234F',
        accountNumber: '123456789',
        accountNumberConfirmation: '123456789',
        ifsc: 'HDFC0001234',
        dateOfBirth: '1990-05-15',
        upiId: 'asha@okhdfc',
      );
      expect(input.toJson(), {
        'full_name': 'Asha Rao',
        'business_name': null,
        'pan': 'ABCPE1234F',
        'date_of_birth': '1990-05-15',
        'bank_account': {
          'account_number': '123456789',
          'account_number_confirmation': '123456789',
          'ifsc': 'HDFC0001234',
        },
        'upi_id': 'asha@okhdfc',
      });
    });
  });

  group('SetupProgress', () {
    test("reads the steps, the required ones and whether it's ready", () {
      final progress = SetupProgress.fromJson({
        'steps': {
          'details': true,
          'location': true,
          'photos': false,
          'amenities': false,
          'gates': false,
          'rates': true,
          'hours': false,
          'something_new': true,
        },
        'required': ['details', 'hours', 'rates', 'gates'],
        'can_submit': false,
      });

      expect(progress.isDone(SetupStep.details), isTrue);
      expect(progress.isDone(SetupStep.photos), isFalse);
      expect(progress.isRequired(SetupStep.photos), isFalse);
      expect(progress.isRequired(SetupStep.gates), isTrue);
      expect(progress.missing, [SetupStep.gates, SetupStep.hours]);
      expect(progress.next, SetupStep.gates);
      expect(progress.canSubmit, isFalse);
    });

    test('missing or malformed means nothing done', () {
      expect(SetupProgress.fromJson(null), SetupProgress.empty);
      expect(SetupProgress.fromJson('x').canSubmit, isFalse);
      final facility = OwnerParkingLot.fromJson(
        facilityJson()['data']! as Map<String, dynamic>,
      );
      expect(facility.setupProgress, SetupProgress.empty);
    });

    test('is read from the owner facility', () {
      final json = (facilityJson()['data']! as Map<String, dynamic>)
        ..['setup_progress'] = {
          'steps': {'details': true},
          'required': ['details'],
          'can_submit': true,
        };
      final facility = OwnerParkingLot.fromJson(json);
      expect(facility.setupProgress.canSubmit, isTrue);
      expect(facility.setupProgress.next, isNot(SetupStep.details));
    });
  });

  group('gates and amenity photos', () {
    test('a gate reads its type, pin and photo', () {
      final gate = FacilityGate.fromJson({
        'id': 'g1',
        'name': 'Main gate',
        'type': 'both',
        'latitude': '12.9726',
        'longitude': 77.5956,
        'photo_url': 'https://files.test/g1',
        'sort_order': 2,
      });
      expect(gate.type, GateType.both);
      expect(gate.latitude, 12.9726);
      expect(gate.photoUrl, 'https://files.test/g1');
      expect(gate.sortOrder, 2);
      expect(
        FacilityGate.fromJson({
          'id': 'g2',
          'name': 'Side',
          'type': 'tunnel',
          'latitude': 1,
          'longitude': 2,
        }).type,
        GateType.unknown,
      );
    });

    test('the public facility has gates and amenities with photos', () {
      final json = lotJson()['data']! as Map<String, dynamic>;
      json['amenities'] = [
        {
          'code': 'cctv',
          'name': 'CCTV',
          'photos': [
            {'id': 'p1', 'url': 'https://files.test/p1'},
          ],
        },
        {'code': 'covered', 'name': 'Covered'},
        'ev',
      ];
      json['gates'] = [
        {
          'id': 'g1',
          'name': 'Main gate',
          'type': 'entry',
          'latitude': 12.97,
          'longitude': 77.6,
          'photo_url': null,
          'sort_order': 0,
        },
      ];
      final lot = ParkingLot.fromJson(json);

      expect(lot.amenities.map((a) => a.code), ['cctv', 'covered', 'ev']);
      expect(lot.amenities.first.photos.single.url, 'https://files.test/p1');
      expect(lot.amenities[1].photos, isEmpty);
      expect(lot.gates.single.name, 'Main gate');
      expect(lot.gates.single.photoUrl, isNull);
    });

    test('an older facility without gates or amenity photos still reads', () {
      final lot = ParkingLot.fromJson(
        lotJson()['data']! as Map<String, dynamic>,
      );
      expect(lot.gates, isEmpty);
      expect(lot.amenities.single.name, 'CCTV');
      expect(lot.amenities.single.photos, isEmpty);
    });
  });
}
