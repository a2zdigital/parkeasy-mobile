import 'package:app/core/api/api_client.dart';
import 'package:app/core/api/pagination.dart';
import 'package:app/core/providers.dart';
import 'package:app/features/booking/data/models/booking.dart';
import 'package:app/features/gate/data/occupancy.dart';
import 'package:app/features/gate/data/walk_in_receipt.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final walkInRepositoryProvider = Provider<WalkInRepository>(
  (ref) => WalkInRepository(ref.watch(apiClientProvider)),
);

/// Which walk-ins to list.
enum WalkInListStatus {
  parked('parked'),
  completed('completed');

  const WalkInListStatus(this.wire);

  final String wire;
}

/// Vehicles parked at the gate without the app, and how full a facility
/// is. The owner and the facility's attendants use the same endpoints; the
/// API decides who may.
class WalkInRepository {
  const WalkInRepository(this._api);

  final ApiClient _api;

  /// Parks a walk-in. Returns the booking, parked. Throws
  /// `SLOT_UNAVAILABLE` when full, `VEHICLE_ALREADY_BOOKED`,
  /// `VEHICLE_TYPE_NOT_SUPPORTED` or `PARKING_LOT_NOT_BOOKABLE`.
  Future<Booking> park(
    String lotId, {
    required String vehicleNumber,
    required String vehicleType,
    String? note,
    required String idempotencyKey,
  }) async => Booking.fromJson(
    ApiClient.object(
      await _api.post(
        '/owner/parking-lots/$lotId/walk-ins',
        body: {
          'vehicle_number': vehicleNumber,
          'vehicle_type': vehicleType,
          'note': ?note,
        },
        idempotencyKey: idempotencyKey,
      ),
    ),
  );

  /// Checks a walk-in out and records how it paid. Throws
  /// `ALREADY_CHECKED_OUT` or `INVALID_BOOKING_STATE`.
  Future<WalkInReceipt> checkOut(
    String bookingId, {
    required WalkInPaymentMethod method,
    required String idempotencyKey,
  }) async => WalkInReceipt.fromEnvelope(
    await _api.post(
      '/owner/walk-ins/$bookingId/check-out',
      body: {'method': method.wire},
      idempotencyKey: idempotencyKey,
    ),
    chosen: method,
  );

  Future<CursorPage<Booking>> list(
    String lotId, {
    WalkInListStatus status = WalkInListStatus.parked,
    String? cursor,
  }) async => CursorPage.fromJson(
    await _api.get(
      '/owner/parking-lots/$lotId/walk-ins',
      query: {'filter[status]': status.wire, 'cursor': cursor},
    ),
    Booking.fromJson,
  );

  Future<Occupancy> occupancy(String lotId) async => Occupancy.fromJson(
    ApiClient.object(await _api.get('/owner/parking-lots/$lotId/occupancy')),
  );
}
