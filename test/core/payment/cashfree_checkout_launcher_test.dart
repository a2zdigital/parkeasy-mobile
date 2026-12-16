import 'package:app/core/payment/cashfree_checkout_launcher.dart';
import 'package:app/core/payment/checkout_launcher.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeSdk implements CashfreeSdk {
  _FakeSdk(this.event);

  final CashfreeSdkEvent? event;
  final List<CashfreeCheckoutRequest> opened = [];

  @override
  Future<CashfreeSdkEvent> open(CashfreeCheckoutRequest request) async {
    opened.add(request);
    final next = event;
    if (next == null) throw StateError('SDK refused');
    return next;
  }
}

void main() {
  const request = CashfreeCheckoutRequest(
    orderId: 'order_abc',
    paymentSessionId: 'session_test_abc',
    environment: CashfreeEnvironment.sandbox,
  );

  Future<CheckoutResult> open(CashfreeSdkEvent? event) =>
      CashfreeCheckoutLauncher(sdk: _FakeSdk(event)).open(request);

  test('verify is "completed" with only the order id, never proof', () async {
    final result = await open(const CashfreeVerify('order_abc'));

    expect(result.outcome, CheckoutOutcome.completed);
    final receipt = result.receipt!;
    expect(receipt.orderId, 'order_abc');
  });

  test('the receipt names the order we opened, not the echo', () async {
    final result = await open(const CashfreeVerify('other'));

    expect(result.receipt?.orderId, 'order_abc');
  });

  test('a cancelled window is dismissed', () async {
    expect(
      (await open(const CashfreeError(code: 'action_cancelled'))).outcome,
      CheckoutOutcome.dismissed,
    );
    expect(
      (await open(const CashfreeError(status: 'CANCELLED'))).outcome,
      CheckoutOutcome.dismissed,
    );
  });

  test('any other error is failed, with no receipt', () async {
    final result = await open(
      const CashfreeError(code: 'payment_failed', status: 'FAILED'),
    );

    expect(result.outcome, CheckoutOutcome.failed);
    expect(result.receipt, isNull);
  });

  test('an SDK that throws is failed, not a crash', () async {
    expect((await open(null)).outcome, CheckoutOutcome.failed);
  });
}
