import 'package:app/features/booking/data/models/booking.dart';
import 'package:app/features/booking/state/active_bookings_notifier.dart';
import 'package:app/features/booking/state/booking_directions.dart';
import 'package:app/features/parking_lot/data/models/parking_lot.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/harness.dart';

void main() {
  final now = DateTime.utc(2026, 11, 2, 4);

  Booking booking(
    String id,
    String status, {
    String startAt = '2026-11-02T04:30:00Z',
    String endAt = '2026-11-02T06:30:00Z',
    String? paymentDeadline,
  }) => Booking.fromJson(
    bookingJson(
      id: id,
      status: status,
      startAt: startAt,
      endAt: endAt,
      paymentDeadline: paymentDeadline,
    ),
  );

  group('activeBookings', () {
    test('payment first, then parked, then the next confirmed', () {
      final result = activeBookings([
        booking(
          'c2',
          'confirmed',
          startAt: '2026-11-02T09:00:00Z',
          endAt: '2026-11-02T10:00:00Z',
        ),
        booking('c1', 'confirmed'),
        booking('p', 'parked'),
        booking(
          'a',
          'awaiting_payment',
          paymentDeadline: '2026-11-02T04:10:00Z',
        ),
      ], now);
      expect(result.map((b) => b.id), ['a', 'p', 'c1', 'c2']);
    });

    test('leaves out lapsed holds, far-off, over and closed bookings', () {
      final result = activeBookings([
        booking(
          'lapsed',
          'awaiting_payment',
          paymentDeadline: '2026-11-02T03:59:00Z',
        ),
        booking('noDeadline', 'awaiting_payment'),
        booking(
          'far',
          'confirmed',
          startAt: '2026-11-04T04:30:00Z',
          endAt: '2026-11-04T06:30:00Z',
        ),
        booking(
          'over',
          'confirmed',
          startAt: '2026-11-02T01:00:00Z',
          endAt: '2026-11-02T03:00:00Z',
        ),
        booking('request', 'pending_approval'),
        booking('done', 'completed'),
      ], now);
      expect(result, isEmpty);
    });

    test('the same booking from two lists counts once', () {
      final one = booking('x', 'parked');
      expect(activeBookings([one, one], now), hasLength(1));
    });
  });

  group('facilityDestination', () {
    ParkingLot lot(List<Map<String, Object?>> gates) => ParkingLot.fromJson({
      ...lotJson()['data']! as Map<String, dynamic>,
      'gates': gates,
    });
    Map<String, Object?> gate(String id, String type, int order, double lat) =>
        {
          'id': id,
          'name': id,
          'type': type,
          'latitude': lat,
          'longitude': 77.6,
          'sort_order': order,
        };

    test('the entry gate with the lowest sort order', () {
      final to = facilityDestination(
        lot([
          gate('exit', 'exit', 0, 1),
          gate('b', 'both', 5, 2),
          gate('e', 'entry', 2, 3),
        ]),
      );
      expect(to.gate?.id, 'e');
      expect(to.point.latitude, 3);
    });

    test('the exit when leaving', () {
      final to = facilityDestination(
        lot([gate('e', 'entry', 0, 3), gate('x', 'exit', 1, 4)]),
        leaving: true,
      );
      expect(to.gate?.id, 'x');
    });

    test('the facility pin without gates', () {
      final to = facilityDestination(lot(const []));
      expect(to.gate, isNull);
      expect(to.point, (latitude: 12.9756, longitude: 77.605));
    });
  });
}
