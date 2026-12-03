import 'package:app/core/payment/checkout_launcher.dart';
import 'package:app/core/payment/razorpay_checkout_launcher.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  CheckoutRequest request({Duration? timeout}) => CheckoutRequest(
    keyId: 'rzp_test_public',
    orderId: 'order_abc',
    amountMinor: 8000,
    currency: 'INR',
    name: 'Parking Co',
    description: 'Booking BK-K2M5XCN4',
    timeout: timeout,
  );

  test('closes the window when the hold ends: timeout in seconds', () {
    final options = RazorpayCheckoutLauncher.options(
      request(timeout: const Duration(minutes: 28)),
    );

    expect(options['timeout'], 1680);
    expect(options['order_id'], 'order_abc');
    expect(options['amount'], 8000);
  });

  test('sends no timeout when there is no deadline', () {
    expect(
      RazorpayCheckoutLauncher.options(request()).containsKey('timeout'),
      isFalse,
    );
  });
}
