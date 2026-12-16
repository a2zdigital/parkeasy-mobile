import 'package:app/core/api/json_converters.dart';
import 'package:app/features/owner/data/models/owner_check_review.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'owner_upi_id.freezed.dart';
part 'owner_upi_id.g.dart';

/// What the live check found for the UPI ID. [unknown] stands for a value
/// added to the API after this app was built.
@JsonEnum(valueField: 'wire')
enum UpiIdStatus {
  /// The UPI ID exists; [OwnerUpiId.nameAtBank] is its registered name.
  verified('verified'),

  /// No UPI ID like this exists.
  notFound('not_found'),

  /// The check could not be made just now.
  unavailable('unavailable'),
  unknown('unknown');

  const UpiIdStatus(this.wire);

  final String wire;
}

/// The UPI ID the owner can be paid to. Only a masked form ever comes back.
@freezed
abstract class OwnerUpiId with _$OwnerUpiId {
  const factory OwnerUpiId({
    required String id,

    /// Such as `ra****@okhdfc`.
    required String upiIdMasked,
    @JsonKey(unknownEnumValue: UpiIdStatus.unknown) required UpiIdStatus status,

    /// The name registered to the UPI ID; null when not checked.
    String? nameAtBank,

    /// Whether [nameAtBank] matches the owner's name. The API decides.
    @Default(false) bool nameMatches,

    /// Whether withdrawals may be sent to it. The API decides.
    @Default(false) bool usableForPayouts,

    /// Who confirmed it: the automatic check, our team, or nobody yet.
    @JsonKey(unknownEnumValue: VerifiedBy.unknown) VerifiedBy? verifiedBy,

    /// How many times the automatic check was tried again by itself.
    int? retryAttempts,

    /// When the automatic check will be tried again; null when it will not.
    @UtcDateTimeConverter() DateTime? nextRetryAt,

    /// Why the last automatic check could not be made, in the API's words.
    String? lastCheckError,

    /// The owner's request for our team to check it, if one was made.
    OwnerCheckReview? manualReview,
    @UtcDateTimeConverter() required DateTime checkedAt,
  }) = _OwnerUpiId;

  factory OwnerUpiId.fromJson(Map<String, dynamic> json) =>
      _$OwnerUpiIdFromJson(json);
}
