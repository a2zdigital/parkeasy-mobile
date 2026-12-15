import 'package:app/features/vehicles/data/models/vehicle.dart';
import 'package:app/features/vehicles/data/models/vehicle_size.dart';
import 'package:app/features/vehicles/data/vehicles_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/harness.dart';

void main() {
  test('parses a vehicle as the API sends it', () {
    final vehicle = Vehicle.fromJson(vehicleJson(nickname: 'Family car'));

    expect(vehicle.registrationNumber, 'KA 01 AB 1234');
    expect(vehicle.nickname, 'Family car');
    expect(vehicle.isDefault, isTrue);
    expect(vehicle.sizeClass, VehicleSize.compact);
    expect(vehicle.makeAndModel, 'Maruti Swift');
    expect(vehicle.seatCapacity, 5);
    expect(vehicle.verifiedAt, DateTime.utc(2026, 11, 1, 10));
  });

  test('a size added to the API later is unknown, not a failure', () {
    final vehicle = Vehicle.fromJson(vehicleJson(sizeClass: 'minibus'));
    final none = Vehicle.fromJson(vehicleJson(sizeClass: null));

    expect(vehicle.sizeClass, VehicleSize.unknown);
    expect(none.sizeClass, isNull);
    expect(VehicleSize.fromWire('suv'), VehicleSize.suv);
    expect(VehicleSize.fromWire(null), isNull);
  });

  test('lists, adds, changes and removes through /vehicles', () async {
    final h = Harness();
    final container = h.container();
    addTearDown(container.dispose);
    final repository = container.read(vehiclesRepositoryProvider);

    h.http.stubs['/vehicles'] = {
      'data': [vehicleJson()],
    };
    expect((await repository.list()).single.id, vehicleId);

    h.http.respond(201, {'data': vehicleJson()});
    await repository.add('KA01AB1234', sizeClass: VehicleSize.sedan);
    expect(h.http.last.method, 'POST');
    expect(h.http.last.path, '/vehicles');
    expect(h.http.lastBody, {
      'registration_number': 'KA01AB1234',
      'size_class': 'sedan',
    });

    h.http.respond(200, {'data': vehicleJson()});
    await repository.makeDefault(vehicleId);
    expect(h.http.last.method, 'PATCH');
    expect(h.http.lastBody, {'is_default': true});

    h.http.respond(200, {'data': vehicleJson()});
    await repository.rename(vehicleId, '');
    expect(h.http.lastBody, {'nickname': null});

    h.http.respond(204, null);
    await repository.remove(vehicleId);
    expect(h.http.last.method, 'DELETE');
    expect(h.http.last.path, '/vehicles/$vehicleId');
  });
}
