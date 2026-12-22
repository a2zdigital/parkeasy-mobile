import 'dart:async';

import 'package:app/core/payment/checkout_launcher.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_cashfree_pg_sdk/api/cferrorresponse/cferrorresponse.dart';
import 'package:flutter_cashfree_pg_sdk/api/cfpayment/cfwebcheckoutpayment.dart';
import 'package:flutter_cashfree_pg_sdk/api/cfpaymentgateway/cfpaymentgatewayservice.dart';
import 'package:flutter_cashfree_pg_sdk/api/cfsession/cfsession.dart';
import 'package:flutter_cashfree_pg_sdk/utils/cfenums.dart';

/// How Cashfree's SDK ended a checkout, in plain values.
sealed class CashfreeSdkEvent {
  const CashfreeSdkEvent();
}

/// The SDK's `verifyPayment` callback: the window closed after a payment
/// attempt. Cashfree says this is **not** success; only the order's status
/// on the server is.
class CashfreeVerify extends CashfreeSdkEvent {
  const CashfreeVerify(this.orderId);

  final String orderId;
}

/// The SDK's `onError` callback.
class CashfreeError extends CashfreeSdkEvent {
  const CashfreeError({this.code, this.status});

  final String? code;
  final String? status;
}

/// The only part of the app that calls Cashfree's SDK. Tests replace it so
/// they never touch the plugin.
abstract interface class CashfreeSdk {
  /// Opens web checkout and reports the first callback.
  Future<CashfreeSdkEvent> open(CashfreeCheckoutRequest request);
}

/// Cashfree's web checkout behind [CheckoutLauncher].
class CashfreeCheckoutLauncher implements CheckoutLauncher {
  CashfreeCheckoutLauncher({CashfreeSdk? sdk})
    : _sdk = sdk ?? PluginCashfreeSdk();

  final CashfreeSdk _sdk;

  /// Error codes Cashfree uses when the payer closes the window.
  static const Set<String> cancelledCodes = {
    'action_cancelled',
    'payment_cancelled',
    'transaction_cancelled_by_user',
  };

  @override
  Future<CheckoutResult> open(CheckoutRequest request) async {
    if (request is! CashfreeCheckoutRequest) {
      return const CheckoutResult(CheckoutOutcome.failed);
    }
    try {
      return outcome(await _sdk.open(request), request);
    } on Object {
      return const CheckoutResult(CheckoutOutcome.failed);
    }
  }

  /// Maps the SDK's callback to how the window closed.
  @visibleForTesting
  static CheckoutResult outcome(
    CashfreeSdkEvent event,
    CheckoutRequest request,
  ) => switch (event) {
    // The receipt carries the order we opened, not whatever the SDK
    // echoed: the API checks that order with Cashfree.
    CashfreeVerify() => CheckoutResult(
      CheckoutOutcome.completed,
      receipt: CheckoutReceipt(orderId: request.orderId),
    ),
    CashfreeError(:final code, :final status)
        when cancelledCodes.contains(code?.toLowerCase()) ||
            status?.toUpperCase() == 'CANCELLED' =>
      const CheckoutResult(CheckoutOutcome.dismissed),
    CashfreeError() => const CheckoutResult(CheckoutOutcome.failed),
  };
}

/// [CashfreeSdk] on the real plugin.
class PluginCashfreeSdk implements CashfreeSdk {
  @override
  Future<CashfreeSdkEvent> open(CashfreeCheckoutRequest request) {
    final result = Completer<CashfreeSdkEvent>();
    void finish(CashfreeSdkEvent event) {
      if (!result.isCompleted) result.complete(event);
    }

    final session = CFSessionBuilder()
        .setEnvironment(switch (request.environment) {
          CashfreeEnvironment.sandbox => CFEnvironment.SANDBOX,
          CashfreeEnvironment.production => CFEnvironment.PRODUCTION,
        })
        .setOrderId(request.orderId)
        .setPaymentSessionId(request.paymentSessionId)
        .build();
    final payment = CFWebCheckoutPaymentBuilder().setSession(session).build();

    CFPaymentGatewayService()
      ..setCallback(
        (orderId) => finish(CashfreeVerify(orderId)),
        (CFErrorResponse error, _) => finish(
          CashfreeError(code: error.getCode(), status: error.getStatus()),
        ),
      )
      ..doPayment(payment);
    return result.future;
  }
}
