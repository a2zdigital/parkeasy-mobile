import 'package:app/core/api/api_client.dart';
import 'package:app/core/api/api_error_code.dart';
import 'package:app/core/api/api_exception.dart';
import 'package:app/core/api/pagination.dart';
import 'package:app/core/providers.dart';
import 'package:app/features/auth/state/session_controller.dart';
import 'package:app/features/auth/state/session_state.dart';
import 'package:app/features/booking/data/models/booking.dart';
import 'package:app/features/gate/data/extra_time_payment.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A signed QR pass from a customer's app (`PE1.…`). It is sent to the API
/// exactly as scanned: never upper-cased, trimmed of dashes or shown.
/// A signed QR pass (PE1 to check in, PE2 to check out): sent exactly as
/// scanned, never retyped or upper-cased.
bool isGatePass(String scanned) {
  final text = scanned.trim();
  return text.startsWith('PE1.') || text.startsWith('PE2.');
}

/// What the person at the gate identifies a booking by: the customer's
/// code or QR pass, or the vehicle's number (for a booking made with a
/// vehicle), with the booking chosen when the number matches several.
class GateCredential {
  /// A code or pass; [vehicleNumber], when the attendant typed or scanned
  /// the plate, is checked against the booking's vehicle
  /// (`VEHICLE_PLATE_MISMATCH` when it differs).
  const GateCredential.code(String this.code, {this.vehicleNumber})
    : bookingId = null;

  const GateCredential.vehicle(String this.vehicleNumber, {this.bookingId})
    : code = null;

  final String? code;
  final String? vehicleNumber;

  /// One of `error.details.bookings`, chosen after
  /// `VEHICLE_HAS_SEVERAL_BOOKINGS`.
  final String? bookingId;

  /// Found by the vehicle's number alone, not a code.
  bool get isVehicle => code == null;

  /// The same number, for the booking chosen from several.
  GateCredential forBooking(String id) =>
      GateCredential.vehicle(vehicleNumber!, bookingId: id);

  Map<String, Object?> toJson() => {
    'code': ?code,
    'vehicle_number': ?vehicleNumber,
    'booking_id': ?bookingId,
  };
}

/// One booking a vehicle number matched, from `error.details.bookings` on
/// `VEHICLE_HAS_SEVERAL_BOOKINGS`.
class GateBookingChoice {
  const GateBookingChoice({
    required this.id,
    required this.reference,
    required this.parkingLotName,
    required this.startAt,
    required this.endAt,
  });

  final String id;
  final String reference;
  final String? parkingLotName;
  final DateTime? startAt;
  final DateTime? endAt;

  /// The bookings listed with [failure]; empty when it lists none.
  static List<GateBookingChoice> listedIn(ApiException failure) {
    final bookings = failure.details?['bookings'];
    if (bookings is! List) return const [];
    return [
      for (final item in bookings)
        if (item case {
          'id': final String id,
          'reference': final String reference,
        })
          GateBookingChoice(
            id: id,
            reference: reference,
            parkingLotName: item['parking_lot_name'] as String?,
            startAt: _time(item['start_at']),
            endAt: _time(item['end_at']),
          ),
    ];
  }

  static DateTime? _time(Object? value) =>
      value is String ? DateTime.tryParse(value)?.toUtc() : null;
}

/// A facility where the signed-in person works the gate.
class GateFacility {
  const GateFacility({required this.id, required this.name});

  final String id;
  final String name;
}

final gateRepositoryProvider = Provider<GateRepository>(
  (ref) => GateRepository(ref.watch(apiClientProvider)),
);

/// The facilities where the signed-in person is a gate attendant. Empty for
/// most people, and for guests (nothing is asked).
final gateFacilitiesProvider = FutureProvider.autoDispose<List<GateFacility>>((
  ref,
) async {
  final signedIn = ref.watch(
    sessionControllerProvider.select((session) => session is SignedIn),
  );
  if (!signedIn) return const [];
  try {
    return await ref.watch(gateRepositoryProvider).facilities();
  } on ApiException {
    return const [];
  }
});

/// The gate for attendants: check vehicles in and out by the customer's code
/// or QR pass, at the facilities an owner gave them.
class GateRepository {
  const GateRepository(this._api);

  final ApiClient _api;

  Future<List<GateFacility>> facilities() async {
    final data = (await _api.get('/gate/facilities'))['data'];
    if (data is! List) throw const ApiException(code: ApiErrorCode.unknown);
    return [
      for (final item in data)
        if (item case {'id': final String id, 'name': final String name})
          GateFacility(id: id, name: name),
    ];
  }

  /// Throws `VEHICLE_HAS_SEVERAL_BOOKINGS` when a vehicle number matches
  /// more than one booking; send it again with the booking chosen.
  Future<Booking> checkIn(GateCredential credential) async => Booking.fromJson(
    ApiClient.object(
      await _api.post('/gate/check-in', body: credential.toJson()),
    ),
  );

  Future<Booking> checkOut(
    GateCredential credential, [
    CheckOutChoice choice = const CheckOutChoice(),
  ]) async => Booking.fromJson(
    ApiClient.object(
      await _api.post(
        '/gate/check-out',
        body: {...credential.toJson(), ...choice.toJson()},
      ),
    ),
  );

  /// Finds the booking a code, pass or vehicle number would check in, with
  /// the customer's first name; changes nothing. The check-in window is
  /// checked only by [checkIn].
  Future<Booking> verifyCheckIn(GateCredential credential) async =>
      Booking.fromJson(
        ApiClient.object(
          await _api.post('/gate/check-in/verify', body: credential.toJson()),
        ),
      );

  /// The vehicles parked now at [lotId], app bookings and walk-ins,
  /// longest parked first; [search] is part of a number plate.
  Future<CursorPage<Booking>> parked(
    String lotId, {
    String? search,
    String? cursor,
  }) async => CursorPage.fromJson(
    await _api.get(
      '/gate/facilities/$lotId/parked',
      query: {
        if (search != null && search.isNotEmpty) 'search': search,
        'cursor': cursor,
      },
    ),
    Booking.fromJson,
  );

  /// Confirmed bookings at [lotId] starting within the next two hours (or
  /// started and not ended), soonest first.
  Future<CursorPage<Booking>> arriving(String lotId, {String? cursor}) async =>
      CursorPage.fromJson(
        await _api.get(
          '/gate/facilities/$lotId/arriving',
          query: {'cursor': cursor},
        ),
        Booking.fromJson,
      );

  /// Finds the parked booking for a code or vehicle number; changes nothing.
  Future<Booking> verifyCheckOut(GateCredential credential) async =>
      Booking.fromJson(
        ApiClient.object(
          await _api.post('/gate/check-out/verify', body: credential.toJson()),
        ),
      );
}
