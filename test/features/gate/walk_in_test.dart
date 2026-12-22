import 'dart:convert';

import 'package:app/core/api/api_error_code.dart';
import 'package:app/features/booking/data/models/booking.dart';
import 'package:app/features/booking/data/models/booking_source.dart';
import 'package:app/features/booking/data/models/booking_status.dart';
import 'package:app/features/gate/data/occupancy.dart';
import 'package:app/features/gate/data/walk_in_receipt.dart';
import 'package:app/features/gate/data/walk_in_repository.dart';
import 'package:app/features/gate/state/walk_in_notifiers.dart';
import 'package:app/features/owner/data/owner_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fakes.dart';
import '../../support/harness.dart';

void main() {
  const lot = '/owner/parking-lots/$facilityId';

  Map<String, dynamic> receiptJson({String amount = '60.00'}) => {
    'data': walkInJson(
      status: 'completed',
      checkedOutAt: '2026-11-02T04:00:00Z',
      total: amount,
    ),
    'meta': {
      'amount': amount,
      'currency': 'INR',
      'payment_method': 'upi_to_owner',
      'receipt_reference': 'RC-000123',
    },
  };

  group('models', () {
    test('a walk-in booking has no customer and says where it came from', () {
      final booking = Booking.fromJson(walkInJson());

      expect(booking.source, BookingSource.walkIn);
      expect(booking.isWalkIn, isTrue);
      expect(booking.walkInNote, 'Keys with the attendant');
      expect(booking.status, BookingStatus.parked);
      expect(booking.vehicle?.registrationNumber, 'KA01AB1234');
      expect(booking.total.isZero, isTrue);
    });

    test('a booking without a source is an app booking; a new one is '
        'unknown', () {
      expect(Booking.fromJson(bookingJson()).source, BookingSource.app);
      expect(
        Booking.fromJson({...bookingJson(), 'source': 'kiosk'}).source,
        BookingSource.unknown,
      );
    });

    test('occupancy reads each pool and the total', () {
      final occupancy = Occupancy.fromJson(
        occupancyJson(
              capacity: 40,
              parkedApp: 12,
              parkedWalkIn: 3,
              bookedUpcoming: 5,
            )['data']!
            as Map<String, dynamic>,
      );

      expect(occupancy.upcomingHours, 2);
      expect(occupancy.asOf, DateTime.utc(2026, 12, 15, 4, 30));
      expect(occupancy.pools.single.vehicleType.name, 'Car');
      expect(occupancy.total.freeNow, 25);
      expect(occupancy.total.parkedNow, 15);
      expect(occupancy.total.parkedWalkIn, 3);
      expect(occupancy.total.bookedUpcoming, 5);
      expect(occupancy.total.isFull, isFalse);
    });

    test('occupancy survives a code-only vehicle type and missing counts', () {
      final occupancy = Occupancy.fromJson({
        'pools': [
          {'pool_id': 'p', 'vehicle_type': 'two_wheeler', 'capacity': 4},
        ],
      });

      expect(occupancy.pools.single.vehicleType.code, 'two_wheeler');
      expect(occupancy.pools.single.vehicleType.name, 'Two Wheeler');
      expect(occupancy.pools.single.counts.freeNow, 0);
      expect(occupancy.total.capacity, 0);
      expect(occupancy.total.isFull, isTrue);
    });

    test('a receipt reads the amount and method from the meta', () {
      final receipt = WalkInReceipt.fromEnvelope(
        receiptJson(),
        chosen: WalkInPaymentMethod.cash,
      );

      expect(receipt.amount.toWire(), '60.00');
      expect(receipt.method, WalkInPaymentMethod.upiToOwner);
      expect(receipt.reference, 'RC-000123');
      expect(receipt.booking.status, BookingStatus.completed);
    });
  });

  group('repository', () {
    late Harness harness;
    late ProviderContainer container;

    setUp(() {
      harness = Harness(token: validToken());
      container = harness.container();
      addTearDown(container.dispose);
    });

    WalkInRepository repository() => container.read(walkInRepositoryProvider);

    test('parks with an idempotency key; the note only when given', () async {
      harness.http.respond(201, {'data': walkInJson()});
      await repository().park(
        facilityId,
        vehicleNumber: 'KA01AB1234',
        vehicleType: 'car',
        idempotencyKey: 'key-1',
      );

      expect(harness.http.last.method, 'POST');
      expect(harness.http.last.path, '$lot/walk-ins');
      expect(harness.http.last.headers['Idempotency-Key'], 'key-1');
      expect(jsonDecode(jsonEncode(harness.http.last.data)), {
        'vehicle_number': 'KA01AB1234',
        'vehicle_type': 'car',
      });
    });

    test('checks out with the method and reads the receipt', () async {
      harness.http.respond(200, receiptJson());
      final receipt = await repository().checkOut(
        walkInId,
        method: WalkInPaymentMethod.cash,
        idempotencyKey: 'key-2',
      );

      expect(harness.http.last.path, '/owner/walk-ins/$walkInId/check-out');
      expect(harness.http.last.headers['Idempotency-Key'], 'key-2');
      expect(harness.http.last.data, {'method': 'cash'});
      expect(receipt.amount.toWire(), '60.00');
    });

    test('lists by status and reads the occupancy', () async {
      harness.http.stubs['$lot/walk-ins'] = pageJson([walkInJson()]);
      final page = await repository().list(
        facilityId,
        status: WalkInListStatus.completed,
      );
      expect(page.items.single.isWalkIn, isTrue);
      expect(harness.http.last.queryParameters['filter[status]'], 'completed');

      harness.http.stubs['$lot/occupancy'] = occupancyJson(capacity: 10);
      final occupancy = await repository().occupancy(facilityId);
      expect(occupancy.total.capacity, 10);
      expect(harness.http.last.path, '$lot/occupancy');
    });

    test('the owner bookings can be filtered to walk-ins', () async {
      harness.http.stubs['/owner/bookings'] = pageJson([walkInJson()]);
      final page = await container
          .read(ownerRepositoryProvider)
          .bookings(source: BookingSource.walkIn);

      expect(page.items.single.isWalkIn, isTrue);
      expect(harness.http.last.queryParameters['filter[source]'], 'walk_in');
    });
  });

  group('parking a walk-in', () {
    late Harness harness;
    late ProviderContainer container;

    setUp(() {
      harness = Harness(token: validToken());
      container = harness.container();
      addTearDown(container.dispose);
    });

    setUp(() {
      // Kept alive for the test, as the open sheet keeps it.
      final sub = container.listen(parkWalkInProvider(facilityId), (_, _) {});
      addTearDown(sub.close);
    });

    ParkWalkInNotifier notifier() =>
        container.read(parkWalkInProvider(facilityId).notifier);

    test('success refreshes the occupancy and the parked list', () async {
      final sub = container.listen(occupancyProvider(facilityId), (_, _) {});
      addTearDown(sub.close);
      await container.read(occupancyProvider(facilityId).future);
      final before = harness.http.requests
          .where((r) => r.path.endsWith('/occupancy'))
          .length;

      harness.http.respond(201, {'data': walkInJson()});
      await notifier().park(
        vehicleNumber: 'KA01AB1234',
        vehicleType: 'car',
        note: '  ',
      );
      await container.read(occupancyProvider(facilityId).future);

      final state = container.read(parkWalkInProvider(facilityId));
      expect(state.parked?.id, walkInId);
      expect(state.failure, isNull);
      expect(
        (harness.http.requests.firstWhere((r) => r.method == 'POST').data
                as Map)
            .containsKey('note'),
        isFalse,
      );
      expect(
        harness.http.requests.where((r) => r.path.endsWith('/occupancy')),
        hasLength(before + 1),
      );
    });

    test('a full facility is kept as the failure', () async {
      harness.http.respond(409, apiError('SLOT_UNAVAILABLE'));
      await notifier().park(vehicleNumber: 'KA01AB1234', vehicleType: 'car');

      final state = container.read(parkWalkInProvider(facilityId));
      expect(state.failure?.code, ApiErrorCode.slotUnavailable);
      expect(state.parked, isNull);
      expect(state.isSubmitting, isFalse);
    });

    test('a retry after a lost answer reuses the key; a new vehicle does '
        'not', () async {
      harness.http.fail(DioExceptionType.connectionError);
      await notifier().park(vehicleNumber: 'KA01AB1234', vehicleType: 'car');
      final first = harness.http.last.headers['Idempotency-Key'];

      harness.http.fail(DioExceptionType.connectionError);
      await notifier().park(vehicleNumber: 'KA01AB1234', vehicleType: 'car');
      expect(harness.http.last.headers['Idempotency-Key'], first);

      harness.http.respond(201, {'data': walkInJson()});
      await notifier().park(vehicleNumber: 'KA02CD5678', vehicleType: 'car');
      expect(harness.http.last.headers['Idempotency-Key'], isNot(first));
    });
  });

  group('checking a walk-in out', () {
    late Harness harness;
    late ProviderContainer container;
    const ref = (lotId: facilityId, bookingId: walkInId);

    setUp(() {
      harness = Harness(token: validToken());
      container = harness.container();
      addTearDown(container.dispose);
      final sub = container.listen(walkInCheckOutProvider(ref), (_, _) {});
      addTearDown(sub.close);
    });

    test('the chosen method is sent and the receipt kept', () async {
      final notifier = container.read(walkInCheckOutProvider(ref).notifier)
        ..choose(WalkInPaymentMethod.upiToOwner);
      harness.http.respond(200, receiptJson());
      await notifier.checkOut();

      final state = container.read(walkInCheckOutProvider(ref));
      expect(harness.http.last.data, {'method': 'upi_to_owner'});
      expect(state.receipt?.reference, 'RC-000123');
      expect(state.isSubmitting, isFalse);
    });

    test('one already gone says so and marks the list stale', () async {
      harness.http.respond(409, apiError('ALREADY_CHECKED_OUT'));
      await container.read(walkInCheckOutProvider(ref).notifier).checkOut();

      final state = container.read(walkInCheckOutProvider(ref));
      expect(state.failure?.code, ApiErrorCode.alreadyCheckedOut);
      expect(state.isStale, isTrue);
      expect(state.receipt, isNull);
    });

    test('a retry after a timeout reuses the key', () async {
      final notifier = container.read(walkInCheckOutProvider(ref).notifier);
      harness.http.fail(DioExceptionType.receiveTimeout);
      await notifier.checkOut();
      final first = harness.http.last.headers['Idempotency-Key'];
      harness.http.respond(200, receiptJson());
      await notifier.checkOut();
      expect(harness.http.last.headers['Idempotency-Key'], first);
    });
  });
}
