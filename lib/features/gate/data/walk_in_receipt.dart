import 'package:app/core/money/money.dart';
import 'package:app/features/booking/data/models/booking.dart';

/// How a walk-in paid at the exit.
enum WalkInPaymentMethod {
  cash('cash'),
  upiToOwner('upi_to_owner');

  const WalkInPaymentMethod(this.wire);

  /// The value as the API writes it.
  final String wire;

  static WalkInPaymentMethod? fromWire(Object? wire) =>
      values.where((method) => method.wire == wire).firstOrNull;
}

/// A walk-in checked out: the completed booking and what was collected.
class WalkInReceipt {
  const WalkInReceipt({
    required this.booking,
    required this.amount,
    required this.method,
    required this.reference,
  });

  /// Reads `{"data": Booking, "meta": {amount, currency, payment_method,
  /// receipt_reference}}`. The amount falls back to the booking's total
  /// when the meta does not carry one.
  static WalkInReceipt fromEnvelope(
    Map<String, dynamic> envelope, {
    required WalkInPaymentMethod chosen,
  }) {
    final data = envelope['data'];
    final booking = Booking.fromJson(
      data is Map ? Map<String, dynamic>.from(data) : const {},
    );
    final meta = envelope['meta'];
    final map = meta is Map ? meta : const <String, Object?>{};
    final currency = map['currency'] is String
        ? map['currency']! as String
        : booking.currency;
    final amount = map['amount'];
    return WalkInReceipt(
      booking: booking,
      amount: amount is String
          ? Money.parse(amount, currency)
          : Money(booking.totalAmount, currency),
      method: WalkInPaymentMethod.fromWire(map['payment_method']) ?? chosen,
      reference: map['receipt_reference'] is String
          ? map['receipt_reference']! as String
          : booking.reference,
    );
  }

  final Booking booking;
  final Money amount;
  final WalkInPaymentMethod method;
  final String reference;
}
