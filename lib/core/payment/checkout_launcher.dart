/// What the payment window reported when it closed.
///
/// **None of these is proof of payment.** Even [completed] only means the
/// window says so; the booking is confirmed solely by our API, which hears
/// from the payment provider directly. The outcome decides only how long
/// the app waits for that confirmation.
enum CheckoutOutcome { completed, dismissed, failed }

/// What the provider's window returned after a payment: the three values
/// our API checks against the order's signature. Not proof of payment.
class CheckoutReceipt {
  const CheckoutReceipt({
    required this.orderId,
    required this.paymentId,
    required this.signature,
  });

  final String orderId;
  final String paymentId;
  final String signature;
}

/// How the window closed, and the receipt when it reports a payment.
class CheckoutResult {
  const CheckoutResult(this.outcome, {this.receipt});

  final CheckoutOutcome outcome;

  /// Present only when the window completed a payment and returned all
  /// three values (an external wallet returns none).
  final CheckoutReceipt? receipt;
}

/// Everything the payment window needs. All of it comes from our API with
/// the order; nothing here is stored in the app.
class CheckoutRequest {
  const CheckoutRequest({
    required this.keyId,
    required this.orderId,
    required this.amountMinor,
    required this.currency,
    required this.name,
    required this.description,
    this.contact,
    this.timeout,
  });

  /// The provider's **public** key ID. The key secret never leaves the
  /// server.
  final String keyId;
  final String orderId;

  /// Amount in the smallest unit (paise).
  final int amountMinor;
  final String currency;

  /// The merchant name shown in the window.
  final String name;
  final String description;

  /// The payer's phone number, to save them typing it.
  final String? contact;

  /// How long the window may stay open before it closes itself: the time
  /// left on the booking's hold, so nobody pays after the space is
  /// released. Null leaves the provider's default.
  final Duration? timeout;
}

/// Opens a payment provider's checkout. The provider's SDK is used only
/// behind this interface, so no feature imports it and tests never touch it.
abstract interface class CheckoutLauncher {
  Future<CheckoutResult> open(CheckoutRequest request);
}
