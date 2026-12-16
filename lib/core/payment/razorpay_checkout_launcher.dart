import 'dart:async';

import 'package:app/core/payment/checkout_launcher.dart';
import 'package:app/core/theme/app_colors.dart';
import 'package:flutter/foundation.dart';
import 'package:razorpay_flutter/razorpay_flutter.dart';

/// How Razorpay's SDK ended a checkout, in plain values.
sealed class RazorpaySdkEvent {
  const RazorpaySdkEvent();
}

/// `EVENT_PAYMENT_SUCCESS`: the window says the payment went through.
class RazorpaySuccess extends RazorpaySdkEvent {
  const RazorpaySuccess({this.orderId, this.paymentId, this.signature});

  final String? orderId;
  final String? paymentId;
  final String? signature;
}

/// `EVENT_PAYMENT_ERROR`; [cancelled] when the payer closed the window.
class RazorpayFailure extends RazorpaySdkEvent {
  const RazorpayFailure({required this.cancelled});

  final bool cancelled;
}

/// `EVENT_EXTERNAL_WALLET`: the payer left for a wallet app. Its result
/// reaches our API like any other.
class RazorpayExternalWallet extends RazorpaySdkEvent {
  const RazorpayExternalWallet();
}

/// The only part of the app that calls Razorpay's SDK. Tests replace it so
/// they never touch the plugin.
abstract interface class RazorpaySdk {
  /// Opens the window with [options] and reports the first event.
  Future<RazorpaySdkEvent> open(Map<String, Object> options);
}

/// Razorpay's standard checkout behind [CheckoutLauncher].
class RazorpayCheckoutLauncher implements CheckoutLauncher {
  RazorpayCheckoutLauncher({RazorpaySdk? sdk})
    : _sdk = sdk ?? PluginRazorpaySdk();

  final RazorpaySdk _sdk;

  @override
  Future<CheckoutResult> open(CheckoutRequest request) async {
    if (request is! RazorpayCheckoutRequest) {
      return const CheckoutResult(CheckoutOutcome.failed);
    }
    try {
      return outcome(await _sdk.open(options(request)), request);
    } on Object {
      return const CheckoutResult(CheckoutOutcome.failed);
    }
  }

  /// Maps the SDK's event to how the window closed.
  @visibleForTesting
  static CheckoutResult outcome(
    RazorpaySdkEvent event,
    RazorpayCheckoutRequest request,
  ) => switch (event) {
    RazorpaySuccess(:final paymentId?, :final signature?) => CheckoutResult(
      CheckoutOutcome.completed,
      // The order we opened, which the API checks the signature against.
      receipt: CheckoutReceipt(
        orderId: request.orderId,
        paymentId: paymentId,
        signature: signature,
      ),
    ),
    // Success without all three values: the API is asked instead.
    RazorpaySuccess() => const CheckoutResult(CheckoutOutcome.completed),
    RazorpayFailure(cancelled: true) => const CheckoutResult(
      CheckoutOutcome.dismissed,
    ),
    RazorpayFailure() => const CheckoutResult(CheckoutOutcome.failed),
    RazorpayExternalWallet() => const CheckoutResult(CheckoutOutcome.completed),
  };

  /// What is passed to Razorpay's `open`. `timeout` is in seconds; the
  /// window closes itself then, as if dismissed.
  @visibleForTesting
  static Map<String, Object> options(RazorpayCheckoutRequest request) {
    final brand = AppColors.light.primary.toARGB32() & 0xFFFFFF;
    final contact = request.contact;
    final timeout = request.timeout;

    return {
      'key': request.keyId,
      'order_id': request.orderId,
      'amount': request.amountMinor,
      'currency': request.currency,
      'name': request.name,
      'description': request.description,
      'theme': {'color': '#${brand.toRadixString(16).padLeft(6, '0')}'},
      'retry': {'enabled': false},
      if (contact != null) 'prefill': {'contact': contact},
      if (timeout != null) 'timeout': timeout.inSeconds,
    };
  }
}

/// [RazorpaySdk] on the real plugin.
class PluginRazorpaySdk implements RazorpaySdk {
  @override
  Future<RazorpaySdkEvent> open(Map<String, Object> options) {
    final razorpay = Razorpay();
    final result = Completer<RazorpaySdkEvent>();

    void finish(RazorpaySdkEvent event) {
      if (result.isCompleted) return;
      razorpay.clear();
      result.complete(event);
    }

    razorpay
      ..on(
        Razorpay.EVENT_PAYMENT_SUCCESS,
        (PaymentSuccessResponse response) => finish(
          RazorpaySuccess(
            orderId: response.orderId,
            paymentId: response.paymentId,
            signature: response.signature,
          ),
        ),
      )
      ..on(
        Razorpay.EVENT_PAYMENT_ERROR,
        (PaymentFailureResponse response) => finish(
          RazorpayFailure(
            cancelled: response.code == Razorpay.PAYMENT_CANCELLED,
          ),
        ),
      )
      ..on(
        Razorpay.EVENT_EXTERNAL_WALLET,
        (ExternalWalletResponse _) => finish(const RazorpayExternalWallet()),
      );

    try {
      razorpay.open(options);
    } on Object {
      finish(const RazorpayFailure(cancelled: false));
    }
    return result.future;
  }
}
