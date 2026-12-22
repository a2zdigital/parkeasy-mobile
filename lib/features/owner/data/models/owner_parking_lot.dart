import 'package:app/core/api/json_converters.dart';
import 'package:app/features/owner/data/models/approval_status.dart';
import 'package:app/features/owner/data/models/approval_tier.dart';
import 'package:app/features/owner/data/models/control_type.dart';
import 'package:app/features/owner/data/models/setup_progress.dart';
import 'package:app/features/parking_lot/data/models/parking_lot.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'owner_parking_lot.freezed.dart';
part 'owner_parking_lot.g.dart';

/// A facility as its owner sees it: the public details plus its review state.
@freezed
abstract class OwnerParkingLot with _$OwnerParkingLot {
  const factory OwnerParkingLot({
    @JsonKey(readValue: _wholeObject) required ParkingLot lot,
    @JsonKey(unknownEnumValue: ApprovalStatus.unknown)
    required ApprovalStatus approvalStatus,
    String? rejectionReason,
    @Default(false) bool isActive,

    /// Paused by the owner: hidden from search, no new bookings.
    @Default(false) bool isPaused,

    /// Null on facilities created before it was asked, or a value this
    /// app does not know.
    @JsonKey(unknownEnumValue: JsonKey.nullForUndefinedEnumValue)
    ControlType? controlType,
    @JsonKey(unknownEnumValue: JsonKey.nullForUndefinedEnumValue)
    ApprovalTier? approvalTier,

    /// While set and in the future, earnings are held for 7 days after
    /// each booking ends.
    @UtcDateTimeConverter() DateTime? probationUntil,

    /// Paused by staff, not the owner: set with [pauseReason].
    @UtcDateTimeConverter() DateTime? pausedAt,
    String? pauseReason,

    /// The guided set-up: which steps are done and whether it can be
    /// submitted. Empty from an API that does not send it.
    @JsonKey(fromJson: SetupProgress.fromJson, toJson: SetupProgress.toJsonOf)
    @Default(SetupProgress.empty)
    SetupProgress setupProgress,
    @UtcDateTimeConverter() DateTime? submittedAt,
    @UtcDateTimeConverter() DateTime? reviewedAt,
    @UtcDateTimeConverter() required DateTime createdAt,
    @UtcDateTimeConverter() required DateTime updatedAt,
  }) = _OwnerParkingLot;

  factory OwnerParkingLot.fromJson(Map<String, dynamic> json) =>
      _$OwnerParkingLotFromJson(json);
}

// The facility's fields sit beside the review fields in the same JSON
// object, so the nested model reads the whole object.
Object? _wholeObject(Map<dynamic, dynamic> json, String key) => json;
