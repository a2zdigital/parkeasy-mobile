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

  test('parses how far a vehicle is trusted', () {
    final owner = Vehicle.fromJson(vehicleJson());
    expect(owner.rcVerified, isTrue);
    expect(owner.isConfirmedOwner, isTrue);
    expect(owner.isSuspended, isFalse);

    final family = Vehicle.fromJson(
      vehicleJson(
        relationship: 'family',
        ownerNameMatched: false,
        linkStatus: 'suspended',
        blocked: true,
        canReportMisuse: true,
      ),
    );
    expect(family.relationship, VehicleRelationship.family);
    expect(family.isConfirmedOwner, isFalse);
    expect(family.isSuspended, isTrue);
    expect(family.blocked, isTrue);
    expect(family.canReportMisuse, isTrue);

    final asking = Vehicle.fromJson(
      vehicleJson(relationship: null, relationshipRequired: true),
    );
    expect(asking.relationship, isNull);
    expect(asking.relationshipRequired, isTrue);
  });

  test('an older API without the trust fields is read safely', () {
    final json = vehicleJson()
      ..remove('rc_verified')
      ..remove('relationship')
      ..remove('link_status')
      ..remove('owner_name_matched');
    final vehicle = Vehicle.fromJson(json);
    expect(vehicle.rcVerified, isFalse);
    expect(vehicle.relationship, isNull);
    expect(vehicle.linkStatus, VehicleLinkStatus.active);

    final newer = Vehicle.fromJson(vehicleJson(relationship: 'cousin'));
    expect(newer.relationship, VehicleRelationship.unknown);
  });

  test('relationship, owner check and misuse report endpoints', () async {
    final h = Harness();
    final container = h.container();
    addTearDown(container.dispose);
    final repository = container.read(vehiclesRepositoryProvider);

    h.http.respond(200, {'data': vehicleJson(relationship: 'driver')});
    final driver = await repository.setRelationship(
      vehicleId,
      VehicleRelationship.driver,
    );
    expect(driver.relationship, VehicleRelationship.driver);
    expect(h.http.last.method, 'PUT');
    expect(h.http.last.path, '/vehicles/$vehicleId/relationship');
    expect(h.http.lastBody, {'relationship': 'driver'});

    h.http.respond(200, {'data': vehicleJson()});
    await repository.checkOwner(vehicleId);
    expect(h.http.last.method, 'POST');
    expect(h.http.last.path, '/vehicles/$vehicleId/owner-check');

    h.http.respond(201, {
      'data': {
        'id': 'r1',
        'registration_number': 'KA 01 AB 1234',
        'status': 'open',
        'suspended_links': 2,
        'created_at': '2026-11-02T04:00:00Z',
      },
    });
    final report = await repository.reportMisuse(vehicleId, note: 'Not me');
    expect(report.suspendedLinks, 2);
    expect(report.status, 'open');
    expect(h.http.last.path, '/vehicles/$vehicleId/misuse-reports');
    expect(h.http.lastBody, {'note': 'Not me'});
  });
}
