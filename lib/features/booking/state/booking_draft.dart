import 'package:app/features/booking/data/models/bay_option.dart';
import 'package:app/features/booking/data/models/quote.dart';
import 'package:app/features/parking_lot/data/models/parking_lot.dart';
import 'package:app/features/vehicles/data/models/vehicle.dart';

/// What the customer chose and the price the API gave for it, carried
/// from the choose-time screen to the review screen.
class BookingDraft {
  const BookingDraft({
    required this.lot,
    required this.vehicle,
    required this.vehicleType,
    required this.startAt,
    required this.endAt,
    required this.quote,
    this.bay,
  });

  /// The bay the customer chose, or null for the first free one.
  final BayOption? bay;

  final ParkingLot lot;

  /// The vehicle the booking is for, chosen first.
  final Vehicle vehicle;

  /// Vehicle-type code, from [vehicle].
  final String vehicleType;
  final DateTime startAt;
  final DateTime endAt;
  final Quote quote;

  /// The display name of the vehicle type, from the facility's pools.
  String get vehicleTypeName {
    for (final pool in lot.pools) {
      if (pool.vehicleType.code == vehicleType) return pool.vehicleType.name;
    }
    return vehicleType;
  }
}
