import 'package:app/app/app.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/harness.dart';

/// While parked, the booking page counts down calmly: the time left until
/// 12:00 with the 15 free minutes after it, then the free minutes left until
/// 12:15, then what happens next. Times are in Kolkata (UTC+5:30).
void main() {
  Map<String, dynamic> parked({String? overstayTotal}) => bookingJson(
    status: 'parked',
    checkedInAt: '2026-11-02T04:35:00Z',
    checkOutCode: 'Q7M3K9TP',
    freeTimeUntil: '2026-11-02T06:45:00Z',
    overstayTotal: overstayTotal,
  );

  Future<void> openAt(
    WidgetTester tester,
    DateTime now, {
    String? overstayTotal,
  }) async {
    final h = Harness(token: validToken(), now: now);
    final booking = parked(overstayTotal: overstayTotal);
    h.http.stubs['/bookings'] = bookingsJson([booking]);
    h.http.stubs['/bookings/$bookingId'] = {'data': booking};
    h.http.respond(200, {'data': userJson()});
    await tester.pumpWidget(
      ProviderScope(overrides: h.overrides, child: const App()),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bookings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ongoing').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('BK-K2M5XCN4'));
    await tester.pumpAndSettle();
  }

  testWidgets('before the end: the time left and the free minutes after', (
    tester,
  ) async {
    await openAt(tester, DateTime.utc(2026, 11, 2, 5, 10));
    expect(
      find.text(
        'Time left: 1 h 20 min. Your parking ends at 12:00 PM, and you also '
        'have 15 free minutes after that.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('after the end: the free time left, calmly', (tester) async {
    await openAt(tester, DateTime.utc(2026, 11, 2, 6, 35));
    expect(
      find.text(
        'Your booked time is over. You still have 10 min of free time, '
        'until 12:15 PM. No rush.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('after the free time: what happens next, then the charge', (
    tester,
  ) async {
    await openAt(tester, DateTime.utc(2026, 11, 2, 6, 50));
    expect(
      find.text(
        "Your free time is over. Extra time is charged at the facility's "
        'rate when you leave.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('once priced, only the charge is shown', (tester) async {
    await openAt(
      tester,
      DateTime.utc(2026, 11, 2, 7, 10),
      overstayTotal: '40.00',
    );
    expect(find.textContaining('Your free time is over'), findsNothing);
    expect(find.textContaining('Extra charge so far: ₹40.00'), findsOneWidget);
  });
}
