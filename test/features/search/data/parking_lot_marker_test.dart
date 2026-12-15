import 'package:app/core/api/api_error_code.dart';
import 'package:app/core/api/api_exception.dart';
import 'package:app/features/search/data/models/parking_lot_marker.dart';
import 'package:app/features/search/data/search_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/harness.dart';

void main() {
  test('parses a map marker as the API sends it', () {
    final marker = ParkingLotMarker.fromJson(markerJson(spacesLeft: 3));

    expect(marker.name, 'MG Road Metro Parking');
    expect(marker.latitude, 12.9756);
    expect(marker.fromHourlyRate?.toWire(), '40.00');
    expect(marker.fromHourlyRate?.currency, 'INR');
    expect(marker.availability, MarkerAvailability.available);
    expect(marker.spacesLeft, 3);
    expect(marker.rating, '4.3');
    expect(marker.ratingCount, 12);
    expect(marker.acceptsOnlinePayment, isTrue);
  });

  test('an unknown availability, no rate and no rating are tolerated', () {
    final marker = ParkingLotMarker.fromJson(
      markerJson(availability: 'crowded', rate: null, rating: null),
    );

    expect(marker.availability, MarkerAvailability.unknown);
    expect(marker.fromHourlyRate, isNull);
    expect(marker.rating, isNull);
    expect(marker.spacesLeft, isNull);
  });

  test('searches a visible box with the vehicle type and window', () async {
    final h = Harness();
    final container = h.container();
    addTearDown(container.dispose);
    h.http.stubs['/parking-lots/map'] = mapJson([
      markerJson(),
      markerJson(id: 'b'),
    ], truncated: true);

    final result = await container
        .read(searchRepositoryProvider)
        .inBounds(
          north: 13,
          south: 12.9,
          east: 77.7,
          west: 77.6,
          vehicleType: 'car',
          startAt: DateTime.utc(2026, 11, 2, 10),
          endAt: DateTime.utc(2026, 11, 2, 12),
        );

    expect(result.markers, hasLength(2));
    expect(result.truncated, isTrue);
    expect(result.maxMarkers, 200);
    expect(h.http.last.path, '/parking-lots/map');
    expect(h.http.last.uri.queryParameters, {
      'north': '13.0',
      'south': '12.9',
      'east': '77.7',
      'west': '77.6',
      'filter[vehicle_type]': 'car',
      'start_at': '2026-11-02T10:00:00.000Z',
      'end_at': '2026-11-02T12:00:00.000Z',
    });
  });

  test('a malformed answer is a failure, not a crash', () async {
    final h = Harness();
    final container = h.container();
    addTearDown(container.dispose);
    h.http.stubs['/parking-lots/map'] = {
      'data': [
        {'id': 'a'},
      ],
    };

    await expectLater(
      container
          .read(searchRepositoryProvider)
          .inBounds(north: 1, south: 0, east: 1, west: 0),
      throwsA(
        isA<ApiException>().having((e) => e.code, 'code', ApiErrorCode.unknown),
      ),
    );
  });
}
