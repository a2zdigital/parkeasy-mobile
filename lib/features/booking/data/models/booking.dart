import 'package:app/core/api/json_converters.dart';
import 'package:app/core/money/money.dart';
import 'package:app/features/booking/data/models/booking_lot_ref.dart';
import 'package:app/features/booking/data/models/booking_source.dart';
import 'package:app/features/booking/data/models/booking_status.dart';
import 'package:app/features/booking/data/models/charge_line.dart';
import 'package:app/features/booking/data/models/overstay.dart';
import 'package:app/features/booking/data/models/payment_mode.dart';
import 'package:app/features/booking/data/models/price_line.dart';
import 'package:app/features/parking_lot/data/models/booking_mode.dart';
import 'package:decimal/decimal.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'booking.freezed.dart';
part 'booking.g.dart';

/// The vehicle a booking was made for, as the booking keeps it (it stays
/// even if the customer removes the vehicle). The owner sees it too, to
/// match the car at the gate; only the customer gets its [id].
@freezed
abstract class BookingVehicle with _$BookingVehicle {
  const BookingVehicle._();

  const factory BookingVehicle({
    String? id,
    required String registrationNumber,
    String? sizeClass,
    String? maker,
    String? model,
    String? colour,

    /// How the customer is connected to the vehicle (`owner`, `family`,
    /// `driver`, `company`, `rented`); null when not said.
    String? relationship,
    bool? rcVerified,
    bool? ownerNameMatched,
    bool? blocked,

    /// `active`, or `suspended` while a misuse report is reviewed.
    String? linkStatus,
  }) = _BookingVehicle;

  factory BookingVehicle.fromJson(Map<String, dynamic> json) =>
      _$BookingVehicleFromJson(json);

  /// Maker, model and colour, such as "Maruti Swift, White"; null when the
  /// RC said none of them.
  String? get description {
    final name = [maker, model].nonNulls.where((p) => p.trim().isNotEmpty);
    final parts = [
      if (name.isNotEmpty) name.join(' '),
      if (colour case final colour? when colour.trim().isNotEmpty) colour,
    ];
    return parts.isEmpty ? null : parts.join(', ');
  }
}

/// A booking as the API reports it. The owner sees the same shape; it never
/// carries the customer's identity, and a walk-in has no customer at all
/// (any `customer` the API sends is not read).
@freezed
abstract class Booking with _$Booking {
  const Booking._();

  const factory Booking({
    required String id,
    required String reference,
    @JsonKey(unknownEnumValue: BookingStatus.unknown)
    required BookingStatus status,
    @JsonKey(unknownEnumValue: BookingMode.unknown)
    required BookingMode bookingMode,
    @JsonKey(unknownEnumValue: PaymentMode.unknown)
    required PaymentMode paymentMode,
    @Default(false) bool paymentRequired,

    /// The app, or a walk-in parked at the gate. Older API builds send
    /// none: those are all app bookings.
    @JsonKey(unknownEnumValue: BookingSource.unknown)
    @Default(BookingSource.app)
    BookingSource source,

    /// What the person at the gate noted about a walk-in, if anything.
    String? walkInNote,

    /// The customer's first name, only for the person at the gate (the
    /// gate's lists and previews); null elsewhere and for walk-ins.
    String? customerFirstName,

    /// In the gate's lists: what to collect if the car left now (the
    /// on-site charge plus any overstay); null when nothing is owed or,
    /// for a walk-in, until it is priced at check-out.
    @MoneyAmountConverter() Decimal? amountDue,
    required BookingLotRef parkingLot,
    required String vehicleType,

    /// The vehicle booked for; null for a booking made without one.
    BookingVehicle? vehicle,

    /// The numbered bay given to this booking; null where any space will do.
    String? spaceLabel,

    /// The gate code (also the QR code's text). Only the customer gets it,
    /// while the booking is confirmed and not yet checked in.
    String? checkInCode,

    /// The separate code for leaving, while parked. Only the customer sees it.
    String? checkOutCode,

    /// Time past the booked end and its price; null when there is none.
    Overstay? overstay,

    /// While parked, when the free time after the booked end runs out.
    @UtcDateTimeConverter() DateTime? freeTimeUntil,

    /// Whether the booking's own charge is paid: paid_online, unpaid,
    /// collected_at_facility or due_at_facility. Null from older API builds.
    String? bookingPaymentStatus,
    @UtcDateTimeConverter() required DateTime startAt,
    @UtcDateTimeConverter() required DateTime endAt,
    required String timezone,
    @Default(<PriceLine>[]) List<PriceLine> priceLines,

    /// What the customer was charged: parking, then any GST on it.
    @Default(<ChargeLine>[]) List<ChargeLine> charges,
    @MoneyAmountConverter() required Decimal baseAmount,
    @MoneyAmountConverter() required Decimal totalAmount,
    required String currency,
    @UtcDateTimeConverter() DateTime? approvalDeadlineAt,
    @UtcDateTimeConverter() DateTime? paymentDeadlineAt,
    @UtcDateTimeConverter() DateTime? confirmedAt,
    @UtcDateTimeConverter() DateTime? checkedInAt,
    @UtcDateTimeConverter() DateTime? checkedOutAt,
    @UtcDateTimeConverter() DateTime? cancelledAt,
    String? cancellationReason,
    bool? refundEligible,

    /// The score the customer gave, once rated. Null from older API builds too.
    int? myRating,

    /// A paid booking cancelled by this time is refunded in full.
    @UtcDateTimeConverter() DateTime? freeCancellationUntil,

    /// What cancelling now would do, decided by the server. Null from older
    /// API builds.
    bool? refundIfCancelledNow,
    @UtcDateTimeConverter() required DateTime createdAt,
  }) = _Booking;

  factory Booking.fromJson(Map<String, dynamic> json) =>
      _$BookingFromJson(json);

  Money get total => Money(totalAmount, currency);

  /// [amountDue] as money; null when the gate has nothing to collect.
  Money? get due => switch (amountDue) {
    final amount? => Money(amount, currency),
    null => null,
  };

  /// Parked at the gate without the app; paid at the facility on exit.
  bool get isWalkIn => source == BookingSource.walkIn;

  /// The booking's amount is still to be collected at the facility; the
  /// person at the gate records it with the check-out.
  bool get paymentDueAtFacility => bookingPaymentStatus == 'due_at_facility';

  /// An online booking whose payment has not gone through: it cannot be
  /// checked out until the customer pays.
  bool get onlinePaymentMissing => bookingPaymentStatus == 'unpaid';

  /// The customer has arrived and has not left yet: parked, or confirmed and
  /// checked in on an API from before the parked status.
  bool get isCheckedIn =>
      status == BookingStatus.parked ||
      (status == BookingStatus.confirmed &&
          checkedInAt != null &&
          checkedOutAt == null);
}
