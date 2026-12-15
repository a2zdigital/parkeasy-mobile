/// What the payment window reported when it closed.
///
/// **None of these is proof of payment.** Even [completed] only means the
/// window says so; the booking is confirmed solely by our API, which hears
/// from the payment provider directly. The outcome decides only how long
/// the app waits for that confirmation.
enum CheckoutOutcome { completed, dismissed, failed }

/// What Cashfree's window returned after a payment attempt: only the
/// order ID. Our API asks Cashfree what became of the order. Not proof of
/// payment.
class CheckoutReceipt {
  const CheckoutReceipt({required this.orderId});

  /// The provider's order the payment belongs to.
  final String orderId;

  /// Identifies this payment attempt, so the same receipt is reported once.
  String get reference => orderId;
}

/// How the window closed, and the receipt when it reports a payment.
class CheckoutResult {
  const CheckoutResult(this.outcome, {this.receipt});

  final CheckoutOutcome outcome;

  /// Present only when the window completed a payment and returned what
  /// the API needs to check it.
  final CheckoutReceipt? receipt;
}

/// Which of Cashfree's environments the order was created in.
enum CashfreeEnvironment { sandbox, production }

/// Everything Cashfree's web checkout needs. All of it comes from our API
/// with the order; nothing here is stored in the app. The payment session
/// ID is a short-lived, single-order value created by our API; it is not a
/// key.
class CheckoutRequest {
  const CheckoutRequest({
    required this.orderId,
    required this.paymentSessionId,
    required this.environment,
  });

  /// The provider's order ID.
  final String orderId;
  final String paymentSessionId;
  final CashfreeEnvironment environment;
}

/// Opens the payment provider's checkout. The provider's SDK is used only
/// behind this interface, so no feature imports it and tests never touch it.
abstract interface class CheckoutLauncher {
  Future<CheckoutResult> open(CheckoutRequest request);
}
