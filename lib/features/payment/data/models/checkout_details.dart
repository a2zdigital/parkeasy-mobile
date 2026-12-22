import 'package:app/core/payment/checkout_launcher.dart';
import 'package:app/features/payment/data/models/payment_order.dart';

/// The contents of an order's `checkout` object, read defensively: it is
/// free-form JSON whose shape belongs to the payment provider.
class CheckoutDetails {
  const CheckoutDetails({
    required this.provider,
    required this.orderId,
    this.amountMinor,
    this.currency,
    this.paymentSessionId,
    this.environment,
    this.keyId,
    this.name,
    this.description,
  });

  /// The simulated provider used by development and test servers.
  static const String fakeProvider = 'fake';
  static const String cashfreeProvider = 'cashfree';
  static const String razorpayProvider = 'razorpay';

  final String provider;
  final String orderId;

  /// The simulated provider and Razorpay: the amount in paise.
  final int? amountMinor;
  final String? currency;

  /// Cashfree's single-order payment session.
  final String? paymentSessionId;
  final CashfreeEnvironment? environment;

  /// Razorpay's public key ID, and what its window shows.
  final String? keyId;
  final String? name;
  final String? description;

  bool get isSimulated => provider == fakeProvider;

  /// Null when the order can no longer be paid, its provider is not one
  /// this build knows, or the object is not in the shape that provider
  /// needs.
  static CheckoutDetails? of(PaymentOrder order) {
    final checkout = order.checkout;
    if (checkout == null) return null;

    String? text(String key) {
      final value = checkout[key];
      return value is String && value.isNotEmpty ? value : null;
    }

    final provider = checkout['provider'];
    final orderId = text('order_id');
    if (provider is! String || orderId == null) return null;

    switch (provider) {
      case cashfreeProvider:
        final session = text('payment_session_id');
        final environment = switch (checkout['environment']) {
          'sandbox' => CashfreeEnvironment.sandbox,
          'production' => CashfreeEnvironment.production,
          _ => null,
        };
        if (session == null || environment == null) return null;
        return CheckoutDetails(
          provider: provider,
          orderId: orderId,
          paymentSessionId: session,
          environment: environment,
        );
      case razorpayProvider:
        final keyId = text('key_id');
        final amount = checkout['amount_minor'];
        final currency = text('currency');
        if (keyId == null ||
            amount is! int ||
            amount <= 0 ||
            currency == null) {
          return null;
        }
        return CheckoutDetails(
          provider: provider,
          orderId: orderId,
          keyId: keyId,
          amountMinor: amount,
          currency: currency,
          name: text('name'),
          description: text('description'),
        );
      case fakeProvider:
        final amount = checkout['amount_minor'];
        final currency = text('currency');
        if (amount is! int || amount <= 0 || currency == null) return null;
        return CheckoutDetails(
          provider: provider,
          orderId: orderId,
          amountMinor: amount,
          currency: currency,
        );
      default:
        return null;
    }
  }
}
