import 'package:app/core/payment/checkout_launcher.dart';
import 'package:app/core/payment/razorpay_checkout_launcher.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeSdk implements RazorpaySdk {
  _FakeSdk(this.event);

  final RazorpaySdkEvent? event;
  final List<Map<String, Object>> opened = [];

  @override
  Future<RazorpaySdkEvent> open(Map<String, Object> options) async {
    opened.add(options);
    final next = event;
    if (next == null) throw StateError('SDK refused');
    return next;
  }
}

class _Recording implements CheckoutLauncher {
  final List<CheckoutRequest> opened = [];

  @override
  Future<CheckoutResult> open(CheckoutRequest request) async {
    opened.add(request);
    return const CheckoutResult(CheckoutOutcome.dismissed);
  }
}

void main() {
  RazorpayCheckoutRequest request({Duration? timeout}) =>
      RazorpayCheckoutRequest(
        keyId: 'rzp_test_public',
        orderId: 'order_abc',
        amountMinor: 8000,
        currency: 'INR',
        name: 'Parking Co',
        description: 'Booking BK-K2M5XCN4',
        timeout: timeout,
      );

  Future<CheckoutResult> open(RazorpaySdkEvent? event) =>
      RazorpayCheckoutLauncher(sdk: _FakeSdk(event)).open(request());

  test('closes the window when the hold ends: timeout in seconds', () {
    final options = RazorpayCheckoutLauncher.options(
      request(timeout: const Duration(minutes: 28)),
    );

    expect(options['timeout'], 1680);
    expect(options['key'], 'rzp_test_public');
    expect(options['order_id'], 'order_abc');
    expect(options['amount'], 8000);
  });

  test('sends no timeout when there is no deadline', () {
    expect(
      RazorpayCheckoutLauncher.options(request()).containsKey('timeout'),
      isFalse,
    );
  });

  test('success returns the signed receipt for the order we opened', () async {
    final result = await open(
      const RazorpaySuccess(
        orderId: 'other',
        paymentId: 'pay_abc',
        signature: 'sig_abc',
      ),
    );

    expect(result.outcome, CheckoutOutcome.completed);
    expect(result.receipt?.orderId, 'order_abc');
    expect(result.receipt?.paymentId, 'pay_abc');
    expect(result.receipt?.signature, 'sig_abc');
    expect(result.receipt?.isSigned, isTrue);
  });

  test('success without a signature is completed with no receipt', () async {
    final result = await open(const RazorpaySuccess(paymentId: 'pay_abc'));

    expect(result.outcome, CheckoutOutcome.completed);
    expect(result.receipt, isNull);
  });

  test('an external wallet is completed with no receipt', () async {
    final result = await open(const RazorpayExternalWallet());

    expect(result.outcome, CheckoutOutcome.completed);
    expect(result.receipt, isNull);
  });

  test('cancelled is dismissed; any other error failed', () async {
    expect(
      (await open(const RazorpayFailure(cancelled: true))).outcome,
      CheckoutOutcome.dismissed,
    );
    expect(
      (await open(const RazorpayFailure(cancelled: false))).outcome,
      CheckoutOutcome.failed,
    );
  });

  test('an SDK that throws is failed, not a crash', () async {
    expect((await open(null)).outcome, CheckoutOutcome.failed);
  });

  test('the provider launcher opens the order\'s provider', () async {
    final cashfree = _Recording();
    final razorpay = _Recording();
    final launcher = ProviderCheckoutLauncher(
      cashfree: cashfree,
      razorpay: razorpay,
    );

    await launcher.open(request());
    await launcher.open(
      const CashfreeCheckoutRequest(
        orderId: 'order_cf',
        paymentSessionId: 'session_test_abc',
        environment: CashfreeEnvironment.sandbox,
      ),
    );

    expect(razorpay.opened.single.orderId, 'order_abc');
    expect(cashfree.opened.single.orderId, 'order_cf');
  });
}
