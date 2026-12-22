import 'package:app/core/api/json_converters.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'owner_check_review.freezed.dart';
part 'owner_check_review.g.dart';

/// Who confirmed a bank account or UPI ID. [unknown] stands for a value
/// added to the API after this app was built.
@JsonEnum(valueField: 'wire')
enum VerifiedBy {
  /// The automatic check with the bank network.
  provider('provider'),

  /// Our team, after the owner asked them to check it.
  staff('staff'),
  unknown('unknown');

  const VerifiedBy(this.wire);

  final String wire;
}

/// Where a request for our team to check a bank account or UPI ID stands.
@JsonEnum(valueField: 'wire')
enum ReviewStatus {
  pending('pending'),
  verified('verified'),
  rejected('rejected'),
  unknown('unknown');

  const ReviewStatus(this.wire);

  final String wire;
}

/// The owner's request for our team to check a bank account or UPI ID
/// that the automatic check could not confirm.
@freezed
abstract class OwnerCheckReview with _$OwnerCheckReview {
  const factory OwnerCheckReview({
    required String id,
    @JsonKey(unknownEnumValue: ReviewStatus.unknown)
    required ReviewStatus status,
    String? requestedBy,
    @UtcDateTimeConverter() DateTime? requestedAt,
    @UtcDateTimeConverter() DateTime? decidedAt,

    /// Why our team could not confirm it, when rejected.
    String? reason,
  }) = _OwnerCheckReview;

  factory OwnerCheckReview.fromJson(Map<String, dynamic> json) =>
      _$OwnerCheckReviewFromJson(json);
}
