import 'package:app/core/api/api_error_code.dart';
import 'package:app/features/vehicles/data/models/vehicle_size.dart';
import 'package:app/features/vehicles/state/add_vehicle_notifier.dart';
import 'package:app/features/vehicles/state/vehicles_notifier.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/harness.dart';

void main() {
  late Harness h;
  late ProviderContainer container;

  setUp(() {
    h = Harness();
    container = h.container();
    addTearDown(container.dispose);
    container
      ..listen(addVehicleProvider, (_, _) {})
      ..listen(vehiclesProvider, (_, _) {});
  });

  AddVehicleState state() => container.read(addVehicleProvider);
  AddVehicleNotifier adding() => container.read(addVehicleProvider.notifier);

  test('sends the number cleaned and keeps the saved vehicle', () async {
    h.http.respond(201, {'data': vehicleJson()});

    await adding().submit(' ka-01 ab 1234 ', nickname: '  ');

    expect(h.http.lastBody, {'registration_number': 'KA01AB1234'});
    expect(state().saved?.id, vehicleId);
    expect(state().failure, isNull);
  });

  test('asks for the size the API offers, then sends it again', () async {
    h.http.respond(
      422,
      apiError(
        'VEHICLE_SIZE_REQUIRED',
        details: {
          'size_classes': ['compact', 'sedan', 'suv', 'large'],
        },
      ),
    );

    await adding().submit('KA01AB1234', nickname: 'Office');

    expect(state().needsSize, isTrue);
    expect(state().sizeChoices, [
      VehicleSize.compact,
      VehicleSize.sedan,
      VehicleSize.suv,
      VehicleSize.large,
    ]);
    expect(state().failure, isNull);

    h.http.respond(201, {'data': vehicleJson(sizeSource: 'customer')});
    await adding().chooseSize(VehicleSize.suv);

    expect(h.http.lastBody, {
      'registration_number': 'KA01AB1234',
      'nickname': 'Office',
      'size_class': 'suv',
    });
    expect(state().saved?.sizeSource, 'customer');
  });

  for (final (code, status) in [
    ('VEHICLE_NUMBER_INVALID', 422),
    ('VEHICLE_NOT_FOUND_AT_RTO', 422),
    ('VEHICLE_RC_INACTIVE', 422),
    ('VEHICLE_RC_EXPIRED', 422),
    ('VEHICLE_TYPE_NOT_ALLOWED', 422),
    ('VEHICLE_ALREADY_ADDED', 409),
    ('VEHICLE_LIMIT_REACHED', 422),
    ('VEHICLE_LOOKUP_LIMIT_REACHED', 429),
    ('RC_CHECK_UNAVAILABLE', 503),
  ]) {
    test('keeps $code for the screen to explain', () async {
      h.http.respond(status, apiError(code));

      await adding().submit('KA01AB1234');

      expect(state().failure?.code, ApiErrorCode.fromWire(code));
      expect(state().failure?.code, isNot(ApiErrorCode.unknown));
      expect(state().saved, isNull);
      expect(state().isChecking, isFalse);
    });
  }

  test('the list is read again after every change', () async {
    h.http.stubs['/vehicles'] = {
      'data': [
        vehicleJson(),
        vehicleJson(id: 'v2', number: 'KA 02 CD 5678', isDefault: false),
      ],
    };
    await container.read(vehiclesProvider.future);

    h.http.stubs['/vehicles'] = {
      'data': [
        vehicleJson(id: 'v2', number: 'KA 02 CD 5678'),
        vehicleJson(isDefault: false),
      ],
    };
    h.http.respond(200, {'data': vehicleJson(id: 'v2')});
    final failure = await container
        .read(vehiclesProvider.notifier)
        .makeDefault('v2');

    expect(failure, isNull);
    expect(container.read(vehiclesProvider).value?.first.id, 'v2');
  });

  test('a refused change is returned, the list kept', () async {
    h.http.stubs['/vehicles'] = {
      'data': [vehicleJson()],
    };
    await container.read(vehiclesProvider.future);

    h.http.respond(404, apiError('NOT_FOUND'));
    final failure = await container
        .read(vehiclesProvider.notifier)
        .remove(vehicleId);

    expect(failure?.code, ApiErrorCode.notFound);
    expect(container.read(vehiclesProvider).value, hasLength(1));
  });
}
