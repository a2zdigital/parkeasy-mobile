import 'package:app/core/api/json_converters.dart';
import 'package:app/features/vehicles/data/models/vehicle_size.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'vehicle.freezed.dart';
part 'vehicle.g.dart';

/// A customer's vehicle and what its RC says. Never the RC owner's details.
@freezed
abstract class Vehicle with _$Vehicle {
  const Vehicle._();

  const factory Vehicle({
    required String id,

    /// Grouped for display by the API, such as `KA 01 AB 1234`.
    required String registrationNumber,
    String? nickname,
    @Default(false) bool isDefault,
    @JsonKey(unknownEnumValue: VehicleSize.unknown) VehicleSize? sizeClass,

    /// The API's name for the size, such as "SUV or MUV".
    String? sizeLabel,

    /// `rc`, or `customer` when the customer chose the size.
    String? sizeSource,

    /// The capacity pool type it parks in: `car` or `two_wheeler`.
    String? vehicleType,
    String? maker,
    String? model,
    String? colour,
    String? fuel,

    /// Seats on the RC, driver included.
    int? seatCapacity,

    /// The RC's validity date, as the API writes it (`YYYY-MM-DD`).
    String? rcValidUntil,
    @UtcDateTimeConverter() DateTime? verifiedAt,
    @UtcDateTimeConverter() required DateTime createdAt,
  }) = _Vehicle;

  factory Vehicle.fromJson(Map<String, dynamic> json) =>
      _$VehicleFromJson(json);

  /// Maker and model, such as "Maruti Swift"; null when the RC had neither.
  String? get makeAndModel {
    final parts = [maker, model].nonNulls.where((p) => p.trim().isNotEmpty);
    return parts.isEmpty ? null : parts.join(' ');
  }
}
