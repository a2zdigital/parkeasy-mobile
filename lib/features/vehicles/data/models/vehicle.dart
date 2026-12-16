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

    /// The RTO confirmed the registration.
    @Default(false) bool rcVerified,

    /// Our team blocked the vehicle; it cannot be booked.
    @Default(false) bool blocked,

    /// How the customer is connected to the vehicle; null until they say.
    @JsonKey(unknownEnumValue: VehicleRelationship.unknown)
    VehicleRelationship? relationship,

    /// The RC owner's name matched the customer's name.
    @Default(false) bool ownerNameMatched,

    /// The customer must say how the vehicle is theirs before booking.
    @Default(false) bool relationshipRequired,

    /// `suspended` while our team reviews a misuse report.
    @JsonKey(unknownEnumValue: VehicleLinkStatus.active)
    @Default(VehicleLinkStatus.active)
    VehicleLinkStatus linkStatus,

    /// The customer may report that someone else added this vehicle.
    @Default(false) bool canReportMisuse,

    /// The last RC owner-name check; null until one ran.
    OwnerCheck? ownerCheck,
  }) = _Vehicle;

  factory Vehicle.fromJson(Map<String, dynamic> json) =>
      _$VehicleFromJson(json);

  /// The registered owner, by name.
  bool get isConfirmedOwner =>
      relationship == VehicleRelationship.owner && ownerNameMatched;

  bool get isSuspended => linkStatus == VehicleLinkStatus.suspended;

  /// Maker and model, such as "Maruti Swift"; null when the RC had neither.
  String? get makeAndModel {
    final parts = [maker, model].nonNulls.where((p) => p.trim().isNotEmpty);
    return parts.isEmpty ? null : parts.join(' ');
  }
}

/// The result of matching the RC owner's name with the customer's name.
@freezed
abstract class OwnerCheck with _$OwnerCheck {
  const factory OwnerCheck({
    @JsonKey(unknownEnumValue: OwnerCheckResult.unknown)
    required OwnerCheckResult result,

    /// The account name the RC owner's name was compared with.
    String? comparedWith,

    /// Whether a recent RTO answer was reused or the RTO was asked.
    @JsonKey(unknownEnumValue: OwnerCheckSource.unknown)
    OwnerCheckSource? source,
  }) = _OwnerCheck;

  factory OwnerCheck.fromJson(Map<String, dynamic> json) =>
      _$OwnerCheckFromJson(json);
}

enum OwnerCheckResult {
  @JsonValue('matched')
  matched,
  @JsonValue('not_matched')
  notMatched,
  unknown,
}

enum OwnerCheckSource {
  @JsonValue('recent_answer')
  recentAnswer,
  @JsonValue('rto')
  rto,
  unknown,
}

/// How a customer is connected to a vehicle they added.
enum VehicleRelationship {
  @JsonValue('owner')
  owner,
  @JsonValue('family')
  family,
  @JsonValue('driver')
  driver,
  @JsonValue('company')
  company,
  @JsonValue('rented')
  rented,
  unknown;

  /// The choices the customer can make; owner is only set by the RC check.
  static const chosen = [family, driver, company, rented];

  String get wire => name;
}

enum VehicleLinkStatus {
  @JsonValue('active')
  active,
  @JsonValue('suspended')
  suspended,
}

/// What `POST /vehicles/{id}/misuse-reports` answers.
class MisuseReport {
  const MisuseReport({
    required this.id,
    required this.status,
    required this.suspendedLinks,
  });

  factory MisuseReport.fromJson(Map<String, dynamic> json) => MisuseReport(
    id: json['id'] as String,
    status: json['status'] as String? ?? 'open',
    suspendedLinks: (json['suspended_links'] as num?)?.toInt() ?? 0,
  );

  final String id;
  final String status;

  /// How many other accounts' links to the vehicle were paused.
  final int suspendedLinks;
}
