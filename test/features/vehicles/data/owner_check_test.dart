import 'package:app/core/api/api_error_code.dart';
import 'package:app/features/vehicles/data/models/vehicle.dart';
import 'package:app/features/vehicles/state/vehicle_trust_notifier.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/harness.dart';

void main() {
  test('reads the owner check', () {
    final vehicle = Vehicle.fromJson(
      vehicleJson(
        ownerCheck: {
          'result': 'not_matched',
          'compared_with': 'Asha Rao',
          'source': 'recent_answer',
        },
      ),
    );
    expect(vehicle.ownerCheck?.result, OwnerCheckResult.notMatched);
    expect(vehicle.ownerCheck?.comparedWith, 'Asha Rao');
    expect(vehicle.ownerCheck?.source, OwnerCheckSource.recentAnswer);
  });

  test('no check yet is null; values added later are unknown', () {
    expect(Vehicle.fromJson(vehicleJson()).ownerCheck, isNull);
    final later = Vehicle.fromJson(
      vehicleJson(ownerCheck: {'result': 'partial', 'source': 'other'}),
    );
    expect(later.ownerCheck?.result, OwnerCheckResult.unknown);
    expect(later.ownerCheck?.source, OwnerCheckSource.unknown);
  });

  test('the new error codes are known', () {
    expect(
      ApiErrorCode.fromWire('PROVIDER_CHECK_IN_PROGRESS'),
      ApiErrorCode.providerCheckInProgress,
    );
    expect(
      ApiErrorCode.fromWire('VEHICLE_OWNER_ALREADY_CHECKED'),
      ApiErrorCode.vehicleOwnerAlreadyChecked,
    );
  });

  test('a missing or stand-in profile name is a placeholder', () {
    expect(isPlaceholderName(null), isTrue);
    expect(isPlaceholderName('  '), isTrue);
    expect(isPlaceholderName('Customer'), isTrue);
    expect(isPlaceholderName('Asha Rao'), isFalse);
  });
}
