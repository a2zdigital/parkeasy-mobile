import 'package:app/core/api/json_converters.dart';
import 'package:app/features/parking_lot/data/models/gate_type.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'facility_gate.freezed.dart';
part 'facility_gate.g.dart';

/// Where vehicles come in or go out of a facility, with its pin and an
/// optional photo. The photo URL is signed and expires after a few minutes.
@freezed
abstract class FacilityGate with _$FacilityGate {
  const factory FacilityGate({
    required String id,
    required String name,
    @JsonKey(unknownEnumValue: GateType.unknown) required GateType type,
    @FlexibleDoubleConverter() required double latitude,
    @FlexibleDoubleConverter() required double longitude,
    String? photoUrl,
    @Default(0) int sortOrder,
  }) = _FacilityGate;

  factory FacilityGate.fromJson(Map<String, dynamic> json) =>
      _$FacilityGateFromJson(json);
}
