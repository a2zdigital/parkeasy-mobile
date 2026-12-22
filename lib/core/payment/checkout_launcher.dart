/// What the payment window reported when it closed.
///
/// **None of these is proof of payment.** Even [completed] only means the
/// window says so; the booking is confirmed solely by our API, which hears
/// from the payment provider directly. The outcome decides only how long
/// the app waits for that confirmation.
enum CheckoutOutcome { completed, dismissed, failed }

/// What the provider's window returned after a payment attempt. Cashfree
/// returns only the order ID, and our API asks Cashfree what became of it.
/// Razorpay also returns the payment ID and a signature, which our API
/// checks against the order. Not proof of payment.
class CheckoutReceipt {
  const CheckoutReceipt({
    required this.orderId,
    this.paymentId,
    this.signature,
  });

  /// The provider's order the payment belongs to.
  final String orderId;

  /// Razorpay only: the payment and its signature.
  final String? paymentId;
  final String? signature;

  /// Whether this receipt carries Razorpay's signed payment.
  bool get isSigned => paymentId != null && signature != null;

  /// Identifies this payment attempt, so the same receipt is reported once.
  String get reference => paymentId ?? orderId;
}

/// How the window closed, and the receipt when it reports a payment.
class CheckoutResult {
  const CheckoutResult(this.outcome, {this.receipt});

  final CheckoutOutcome outcome;

  /// Present only when the window completed a payment and returned what
  /// the API needs to check it (an external wallet returns none).
  final CheckoutReceipt? receipt;
}

/// Which of Cashfree's environments the order was created in.
enum CashfreeEnvironment { sandbox, production }

/// Everything a provider's window needs. All of it comes from our API with
/// the order; nothing here is stored in the app.
sealed class CheckoutRequest {
  const CheckoutRequest({required this.orderId});

  /// The provider's order ID.
  final String orderId;
}

/// Cashfree's web checkout. The payment session ID is a short-lived,
/// single-order value created by our API; it is not a key.
class CashfreeCheckoutRequest extends CheckoutRequest {
  const CashfreeCheckoutRequest({
    required super.orderId,
    required this.paymentSessionId,
    required this.environment,
  });

  final String paymentSessionId;
  final CashfreeEnvironment environment;
}

/// Razorpay's standard checkout.
class RazorpayCheckoutRequest extends CheckoutRequest {
  const RazorpayCheckoutRequest({
    required super.orderId,
    required this.keyId,
    required this.amountMinor,
    required this.currency,
    required this.name,
    required this.description,
    this.contact,
    this.timeout,
  });

  /// Razorpay's **public** key ID, sent by our API with the order. The key
  /// secret never leaves the server.
  final String keyId;

  /// Amount in the smallest unit (paise).
  final int amountMinor;
  final String currency;

  /// The merchant name shown in the window.
  final String name;
  final String description;

  /// The payer's phone number, to save them typing it.
  final String? contact;

  /// How long the window may stay open before it closes itself: the time
  /// left on the booking's hold. Null leaves the provider's default.
  final Duration? timeout;
}

/// Opens the payment provider's checkout. The provider's SDK is used only
/// behind this interface, so no feature imports it and tests never touch it.
abstract interface class CheckoutLauncher {
  Future<CheckoutResult> open(CheckoutRequest request);
}

/// Opens the window of the provider the order belongs to.
class ProviderCheckoutLauncher implements CheckoutLauncher {
  const ProviderCheckoutLauncher({
    required this.cashfree,
    required this.razorpay,
  });

  final CheckoutLauncher cashfree;
  final CheckoutLauncher razorpay;

  @override
  Future<CheckoutResult> open(CheckoutRequest request) => switch (request) {
    CashfreeCheckoutRequest() => cashfree.open(request),
    RazorpayCheckoutRequest() => razorpay.open(request),
  };
}
