import 'package:app/features/parking_lot/data/models/parking_lot.dart';
import 'package:app/features/vehicles/data/models/vehicle.dart';
import 'package:app/features/vehicles/data/models/vehicle_size.dart';

/// Vehicle-type codes, as the API writes them for capacity pools.
abstract final class BookingVehicleType {
  static const String car = 'car';
  static const String twoWheeler = 'two_wheeler';
  static const String threeWheeler = 'three_wheeler';
}

/// Why a vehicle cannot be chosen for a booking at a facility. The first
/// reason that applies wins, most serious first.
enum VehicleIneligibility {
  blocked,
  suspended,
  rcNotVerified,
  relationshipRequired,

  /// Neither the API's type nor the size says which pool it parks in.
  typeUnknown,

  /// The facility has no active pool for the vehicle's type.
  typeNotTaken,
}

/// The pool type a vehicle parks in: the API's, else read from its size.
/// The booking's vehicle type always comes from here, never a free choice.
String? bookingVehicleType(Vehicle vehicle) {
  final type = vehicle.vehicleType;
  if (type != null && type.isNotEmpty) return type;
  return switch (vehicle.sizeClass) {
    VehicleSize.twoWheeler => BookingVehicleType.twoWheeler,
    VehicleSize.threeWheeler => BookingVehicleType.threeWheeler,
    VehicleSize.compact ||
    VehicleSize.sedan ||
    VehicleSize.suv ||
    VehicleSize.large => BookingVehicleType.car,
    VehicleSize.unknown || null => null,
  };
}

/// Why [vehicle] cannot book at [lot], or null when it can.
VehicleIneligibility? vehicleIneligibility(Vehicle vehicle, ParkingLot lot) {
  if (vehicle.blocked) return VehicleIneligibility.blocked;
  if (vehicle.isSuspended) return VehicleIneligibility.suspended;
  if (!vehicle.rcVerified) return VehicleIneligibility.rcNotVerified;
  if (vehicle.relationshipRequired) {
    return VehicleIneligibility.relationshipRequired;
  }
  final type = bookingVehicleType(vehicle);
  if (type == null) return VehicleIneligibility.typeUnknown;
  final taken = lot.pools.any(
    (pool) => pool.isActive && pool.vehicleType.code == type,
  );
  return taken ? null : VehicleIneligibility.typeNotTaken;
}

/// The vehicle to preselect: the only one that can book, else none.
Vehicle? preselectedVehicle(List<Vehicle> vehicles, ParkingLot lot) {
  final eligible = vehicles
      .where((v) => vehicleIneligibility(v, lot) == null)
      .toList();
  return eligible.length == 1 ? eligible.single : null;
}
