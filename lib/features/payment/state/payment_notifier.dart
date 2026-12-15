import 'package:app/core/api/api_error_code.dart';
import 'package:app/core/api/api_exception.dart';
import 'package:app/core/config/app_identity.dart';
import 'package:app/core/payment/checkout_launcher.dart';
import 'package:app/core/providers.dart';
import 'package:app/features/auth/state/session_controller.dart';
import 'package:app/features/auth/state/session_state.dart';
import 'package:app/features/booking/data/models/booking_status.dart';
import 'package:app/features/booking/state/booking_details_notifier.dart';
import 'package:app/features/booking/state/bookings_notifier.dart';
import 'package:app/features/booking/state/create_booking_notifier.dart';
import 'package:app/features/payment/data/models/booking_payment.dart';
import 'package:app/features/payment/data/models/checkout_details.dart';
import 'package:app/features/payment/data/models/payment_order.dart';
import 'package:app/features/payment/data/models/payment_order_status.dart';
import 'package:app/features/payment/data/payment_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final paymentProvider = NotifierProvider.autoDispose
    .family<PaymentNotifier, PaymentState, String>(PaymentNotifier.new);

/// Waits between checks of the payment's status. Overridden in tests so
/// they do not wait in real time.
final pollDelayProvider = Provider<Future<void> Function(Duration)>(
  (ref) => Future<void>.delayed,
);

enum PaymentStage {
  /// Asking the API for an order.
  starting,

  /// A test server: the tester chooses the outcome.
  readyToSimulate,

  /// The provider's window is open.
  inCheckout,

  /// Asking the API whether the money arrived.
  confirming,

  /// The API confirmed the booking: paid and the space is held.
  succeeded,

  /// The money arrived after the booking's hold ran out (or the booking
  /// was cancelled), so the API released the space and refunds the
  /// payment in full. Not a success, and nothing to pay again.
  paidTooLate,

  /// The API reported the payment failed.
  failed,

  /// The window was closed without paying.
  notCompleted,

  /// The window reported success but the API has not confirmed in time.
  /// The payment may still arrive; the user must not pay again.
  stillPending,

  /// The order cannot be paid by this build.
  unavailable,

  /// The API refused to start or check the payment; see `failure`.
  refused,
}

class PaymentState {
  const PaymentState({required this.stage, this.order, this.failure});

  final PaymentStage stage;
  final PaymentOrder? order;
  final ApiException? failure;
}

/// Takes one booking through paying online.
///
/// The rule this class exists to keep: **a payment has succeeded only
/// when our API says so.** The provider's window can report success for a
/// payment that never settles, and can be closed after a payment that
/// did. So whatever the window says, the API is asked.
class PaymentNotifier extends AutoDisposeFamilyNotifier<PaymentState, String> {
  static const Duration pollInterval = Duration(seconds: 2);

  /// About a minute of checking after the window reports success.
  static const int confirmAttempts = 30;

  /// The shortest time Razorpay's window is given, even when the hold is
  /// about to end: less than this cannot realistically be paid in.
  static const Duration minimumCheckoutTime = Duration(seconds: 60);

  String? _key;
  String? _verifiedPayment;
  bool _disposed = false;

  @override
  PaymentState build(String arg) {
    _disposed = false;
    ref.onDispose(() => _disposed = true);
    Future.microtask(() {
      if (!_disposed) start();
    });
    return const PaymentState(stage: PaymentStage.starting);
  }

  /// Creates the order and opens the way to pay it. Also "Try again".
  Future<void> start() async {
    _set(const PaymentState(stage: PaymentStage.starting));

    final PaymentOrder order;
    try {
      order = await ref
          .read(paymentRepositoryProvider)
          .createOrder(
            arg,
            idempotencyKey: _key ??= ref.read(idempotencyKeyFactoryProvider)(),
          );
      _key = null;
    } on ApiException catch (failure) {
      if (!failure.isTransient) _key = null;
      if (failure.code == ApiErrorCode.paymentAlreadyCompleted) {
        // Paid, but not necessarily booked: a payment that arrived after
        // the hold ran out is refunded. Ask what became of the booking.
        await _confirm(null, confirmAttempts, PaymentStage.stillPending);
      } else {
        _set(PaymentState(stage: PaymentStage.refused, failure: failure));
      }
      return;
    }
    if (_disposed) return;

    if (order.status == PaymentOrderStatus.succeeded) {
      // The order alone does not say whether the booking was confirmed.
      await _confirm(order, confirmAttempts, PaymentStage.stillPending);
      return;
    }

    final details = CheckoutDetails.of(order);
    if (details == null) {
      _set(PaymentState(stage: PaymentStage.unavailable, order: order));
      return;
    }

    if (details.isSimulated) {
      _set(
        PaymentState(
          stage: ref.read(appConfigProvider).enablePaymentSimulation
              ? PaymentStage.readyToSimulate
              : PaymentStage.unavailable,
          order: order,
        ),
      );
      return;
    }

    final request = _request(details, order);
    if (request == null) {
      _set(PaymentState(stage: PaymentStage.unavailable, order: order));
      return;
    }

    _set(PaymentState(stage: PaymentStage.inCheckout, order: order));
    final CheckoutResult result;
    try {
      result = await ref.read(checkoutLauncherProvider).open(request);
    } on Object {
      if (_disposed) return;
      await _confirm(order, 1, PaymentStage.failed);
      return;
    }
    if (_disposed) return;

    switch (result.outcome) {
      case CheckoutOutcome.completed:
        final receipt = result.receipt;
        if (receipt != null && await _verify(order, receipt)) return;
        await _confirm(order, confirmAttempts, PaymentStage.stillPending);
      case CheckoutOutcome.dismissed:
        // Closing the window does not prove nothing was paid: check once.
        await _confirm(order, 1, PaymentStage.notCompleted);
      case CheckoutOutcome.failed:
        await _confirm(order, 1, PaymentStage.failed);
    }
  }

  /// Test servers only: let the tester decide how the payment ends.
  Future<void> simulate({required bool succeed}) async {
    final order = state.order;
    if (state.stage != PaymentStage.readyToSimulate || order == null) return;

    _set(PaymentState(stage: PaymentStage.confirming, order: order));
    try {
      await ref.read(paymentRepositoryProvider).simulate(arg, succeed: succeed);
    } on ApiException catch (failure) {
      _set(
        PaymentState(
          stage: PaymentStage.refused,
          order: order,
          failure: failure,
        ),
      );
      return;
    }
    await _confirm(order, confirmAttempts, PaymentStage.stillPending);
  }

  /// Sends the window's receipt to the API once. Returns true when that
  /// settled the payment (confirmed, or refused as not matching); false
  /// when the answer is still open, so the caller keeps checking.
  Future<bool> _verify(PaymentOrder order, CheckoutReceipt receipt) async {
    // One verification per payment: a second tap or a rebuilt screen
    // must not report the same receipt again.
    if (_verifiedPayment == receipt.reference) return false;
    _verifiedPayment = receipt.reference;

    _set(PaymentState(stage: PaymentStage.confirming, order: order));
    try {
      final payment = await ref
          .read(paymentRepositoryProvider)
          .verify(arg, receipt);
      if (_disposed) return true;
      // Not captured yet: the provider or the webhook finishes it.
      return _settle(payment, order);
    } on ApiException catch (failure) {
      if (_disposed) return true;
      if (failure.code == ApiErrorCode.paymentSignatureInvalid) {
        _set(
          PaymentState(
            stage: PaymentStage.refused,
            order: order,
            failure: failure,
          ),
        );
        return true;
      }
      // Lost connection or the provider was slow: not an answer.
      return false;
    }
  }

  /// Asks the API up to [attempts] times whether the payment arrived, and
  /// ends in [otherwise] if it gives no definite answer.
  Future<void> _confirm(
    PaymentOrder? order,
    int attempts,
    PaymentStage otherwise,
  ) async {
    _set(PaymentState(stage: PaymentStage.confirming, order: order));
    final repository = ref.read(paymentRepositoryProvider);
    final wait = ref.read(pollDelayProvider);

    for (var attempt = 1; attempt <= attempts; attempt++) {
      try {
        final payment = await repository.status(arg);
        if (_disposed) return;

        if (_settle(payment, order)) return;
      } on ApiException {
        // A lost connection while checking is not an answer: keep asking.
        if (_disposed) return;
      }

      if (attempt < attempts) {
        await wait(pollInterval);
        if (_disposed) return;
      }
    }

    _set(PaymentState(stage: otherwise, order: order));
  }

  /// Ends the flow when the API's answer is final, and says whether it was.
  ///
  /// Success is the **booking** being confirmed, never the order alone: a
  /// payment can succeed after the hold ran out, and then the API releases
  /// the space and refunds the money.
  bool _settle(BookingPayment payment, PaymentOrder? order) {
    final latest = payment.order ?? order;
    final paid = switch (latest?.status) {
      PaymentOrderStatus.succeeded ||
      PaymentOrderStatus.partiallyRefunded ||
      PaymentOrderStatus.refunded => true,
      _ => false,
    };

    switch (payment.bookingStatus) {
      // Parked and completed follow confirmed: the booking was paid for.
      case BookingStatus.confirmed ||
          BookingStatus.parked ||
          BookingStatus.completed:
        _finish(PaymentStage.succeeded, latest);
        return true;
      case BookingStatus.expired || BookingStatus.cancelled when paid:
        _finish(PaymentStage.paidTooLate, latest);
        return true;
      default:
        break;
    }
    if (latest?.status == PaymentOrderStatus.failed) {
      _set(PaymentState(stage: PaymentStage.failed, order: latest));
      return true;
    }
    // Paid but the booking not updated yet, or not paid yet: keep asking.
    return false;
  }

  /// What the order's provider needs to open its window. Null when the
  /// order is not one this build can pay.
  CheckoutRequest? _request(CheckoutDetails details, PaymentOrder order) {
    switch (details.provider) {
      case CheckoutDetails.cashfreeProvider:
        final session = details.paymentSessionId;
        final environment = details.environment;
        if (session == null || environment == null) return null;
        return CashfreeCheckoutRequest(
          orderId: details.orderId,
          paymentSessionId: session,
          environment: environment,
        );
      case CheckoutDetails.razorpayProvider:
        final keyId = details.keyId;
        final amount = details.amountMinor;
        final currency = details.currency;
        if (keyId == null || amount == null || currency == null) return null;
        final session = ref.read(sessionControllerProvider);
        return RazorpayCheckoutRequest(
          orderId: details.orderId,
          keyId: keyId,
          amountMinor: amount,
          currency: currency,
          name: details.name ?? appDisplayName,
          description: details.description ?? '',
          contact: session is SignedIn ? session.user.phone : null,
          timeout: _checkoutTime(order),
        );
      default:
        return null;
    }
  }

  /// How long Razorpay's window may stay open: until the hold on the space
  /// ends, so nobody pays for a space that has been released. Null when
  /// the API gives no deadline.
  Duration? _checkoutTime(PaymentOrder order) {
    final deadline = order.expiresAt;
    if (deadline == null) return null;
    final left = deadline.difference(ref.read(clockProvider)().toUtc());
    return left < minimumCheckoutTime ? minimumCheckoutTime : left;
  }

  void _finish(PaymentStage stage, PaymentOrder? order) {
    if (_disposed) return;
    // The booking changed on the server: let its screens reload.
    ref
      ..invalidate(bookingDetailsProvider(arg))
      ..invalidate(bookingsProvider);
    state = PaymentState(stage: stage, order: order);
  }

  void _set(PaymentState next) {
    if (!_disposed) state = next;
  }
}
