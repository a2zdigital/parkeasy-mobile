import 'package:app/core/api/json_converters.dart';
import 'package:decimal/decimal.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'owner_payout.freezed.dart';
part 'owner_payout.g.dart';

/// Where a payout request stands.
///
/// [unknown] stands for a value the API added after this app was built.
@JsonEnum(valueField: 'wire')
enum PayoutStatus {
  pendingReview('pending_review'),
  approved('approved'),
  processing('processing'),
  paid('paid'),
  failed('failed'),
  rejected('rejected'),
  cancelled('cancelled'),

  /// The owner reported a paid payout did not arrive; finance is checking.
  notReceived('not_received'),
  unknown('unknown');

  const PayoutStatus(this.wire);

  /// The value as the API writes it.
  final String wire;
}

/// How an owner asks to be paid.
enum PayoutMethod {
  bankTransfer('bank_transfer'),
  upi('upi');

  const PayoutMethod(this.wire);

  /// The value as the API writes it.
  final String wire;
}

/// How finance settled an owner's "not received" report.
@JsonEnum(valueField: 'wire')
enum NotReceivedResolution {
  /// The transfer was made; the owner should check with their bank.
  confirmed('confirmed'),

  /// The transfer was reversed; the amount is back in the balance.
  reversed('reversed'),
  unknown('unknown');

  const NotReceivedResolution(this.wire);

  final String wire;
}

/// Where a payout is sent. Only masked details ever come back.
@freezed
abstract class PayoutDestination with _$PayoutDestination {
  const factory PayoutDestination({
    required String method,

    /// For a bank transfer the account holder; for UPI the registered name.
    String? accountHolder,

    /// Such as `XXXX6789`.
    String? accountNumberMasked,
    String? ifsc,
    String? upiIdMasked,
    @Default(false) bool verified,
  }) = _PayoutDestination;

  factory PayoutDestination.fromJson(Map<String, dynamic> json) =>
      _$PayoutDestinationFromJson(json);
}

/// The owner's report that a paid payout did not arrive, and how it ended.
@freezed
abstract class PayoutNotReceived with _$PayoutNotReceived {
  const factory PayoutNotReceived({
    @UtcDateTimeConverter() required DateTime reportedAt,
    String? note,

    /// Null while finance is still checking.
    @JsonKey(unknownEnumValue: NotReceivedResolution.unknown)
    NotReceivedResolution? resolution,
    @UtcDateTimeConverter() DateTime? resolvedAt,
    String? resolutionNote,
  }) = _PayoutNotReceived;

  factory PayoutNotReceived.fromJson(Map<String, dynamic> json) =>
      _$PayoutNotReceivedFromJson(json);
}

/// A payout to the owner, as the platform recorded it.
@freezed
abstract class OwnerPayout with _$OwnerPayout {
  const factory OwnerPayout({
    required String id,
    required String reference,
    @MoneyAmountConverter() required Decimal amount,
    required String currency,
    required String method,
    String? upiIdMasked,
    @JsonKey(unknownEnumValue: PayoutStatus.unknown)
    required PayoutStatus status,
    PayoutDestination? destination,

    /// When the platform promises the money; null once settled or unknown.
    @UtcDateTimeConverter() DateTime? expectedPaidBy,
    @UtcDateTimeConverter() DateTime? paidAt,

    /// The bank's reference for the transfer, once paid.
    String? utr,

    /// The API decides whether the owner may still report it not received.
    @Default(false) bool canReportNotReceived,
    @UtcDateTimeConverter() DateTime? notReceivedReportUntil,
    PayoutNotReceived? notReceived,
    @UtcDateTimeConverter() required DateTime createdAt,
  }) = _OwnerPayout;

  factory OwnerPayout.fromJson(Map<String, dynamic> json) =>
      _$OwnerPayoutFromJson(json);
}
