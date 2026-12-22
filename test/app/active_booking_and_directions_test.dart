import 'package:app/app/app.dart';
import 'package:app/core/location/location_service.dart';
import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/features/booking/ui/booking_details_screen.dart';
import 'package:app/features/booking/ui/get_there_screen.dart';
import 'package:app/features/search/ui/explore_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/harness.dart';

/// The active-booking card on Explore, and the way to the facility.
void main() {
  // 09:30 in Bengaluru.
  final now = DateTime.utc(2026, 11, 2, 4);

  Map<String, dynamic> lotWithGates() {
    final lot = lotJson();
    (lot['data']! as Map<String, dynamic>)['gates'] = [
      {
        'id': 'g-exit',
        'name': 'Back lane',
        'type': 'exit',
        'latitude': 12.9700,
        'longitude': 77.6000,
        'sort_order': 0,
      },
      {
        'id': 'g-main',
        'name': 'Main road',
        'type': 'entry',
        'latitude': 12.9760,
        'longitude': 77.6060,
        'sort_order': 1,
      },
    ];
    return lot;
  }

  Future<Harness> start(
    WidgetTester tester,
    List<Map<String, dynamic>> active, {
    bool onMap = false,
  }) async {
    final h = Harness(token: validToken(), now: now)..exploreOnMap = onMap;
    h.http.activeBookings = active;
    h.http.stubs['/parking-lots/01M4JQSZSNAVTVCMS8A7AJ0WJ9'] = lotWithGates();
    h.http.stubs['/bookings'] = bookingsJson(active);
    for (final booking in active) {
      h.http.stubs['/bookings/${booking['id']}'] = {'data': booking};
    }
    h.http.respond(200, {'data': userJson()});
    await tester.pumpWidget(
      ProviderScope(overrides: h.overrides, child: const App()),
    );
    await tester.pumpAndSettle();
    return h;
  }

  testWidgets('the map keeps room for the card only while it shows', (
    tester,
  ) async {
    final withCard = await start(tester, [
      bookingJson(status: 'parked', paymentMode: 'online'),
    ], onMap: true);
    expect(
      withCard.markerMap.lastBottomPadding,
      AppSize.activeBookingCardReserve,
    );
    await tester.pumpWidget(const SizedBox());

    final without = await start(tester, const [], onMap: true);
    expect(without.markerMap.lastBottomPadding, 0);
  });

  testWidgets('no active booking, no card', (tester) async {
    await start(tester, const []);
    expect(find.byType(ExploreScreen), findsOneWidget);
    expect(find.text('Directions'), findsNothing);
    expect(find.text('Pay'), findsNothing);
  });

  testWidgets('awaiting payment: pay by, countdown and Pay', (tester) async {
    await start(tester, [
      bookingJson(
        status: 'awaiting_payment',
        paymentMode: 'online',
        paymentDeadline: '2026-11-02T04:08:00Z',
      ),
    ]);
    expect(find.text('Pay by 9:38 AM'), findsOneWidget);
    expect(find.textContaining('8:00 left to pay'), findsOneWidget);
    expect(find.text('Pay'), findsOneWidget);
    // The countdown stops itself; leave no timer running.
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('confirmed: start, code, directions to the entry gate', (
    tester,
  ) async {
    final h = await start(tester, [bookingJson(checkInCode: '482913')]);
    expect(find.text('Starts in 30 min'), findsOneWidget);
    expect(find.text('Code 482913'), findsOneWidget);

    await tester.tap(find.text('Directions'));
    await tester.pumpAndSettle();
    expect(h.directions.sent.single.to, (latitude: 12.976, longitude: 77.606));
    expect(h.directions.sent.single.twoWheeler, isFalse);
  });

  testWidgets('parked: since, ends, time left, directions to the exit', (
    tester,
  ) async {
    final h = await start(tester, [
      bookingJson(status: 'parked', checkedInAt: '2026-11-02T03:45:00Z'),
    ]);
    expect(find.text('Parked since 9:15 AM · ends 12:00 PM'), findsOneWidget);
    expect(find.text('2 h 30 min left'), findsOneWidget);
    await tester.tap(find.text('Directions'));
    await tester.pumpAndSettle();
    expect(h.directions.sent.single.to, (latitude: 12.97, longitude: 77.6));
  });

  testWidgets('the most urgent first, the rest behind "+N more"', (
    tester,
  ) async {
    await start(tester, [
      bookingJson(id: 'b-conf'),
      bookingJson(
        id: 'b-pay',
        status: 'awaiting_payment',
        paymentMode: 'online',
        paymentDeadline: '2026-11-02T04:08:00Z',
      ),
    ]);
    expect(find.text('Pay'), findsOneWidget);
    expect(find.text('+1 more'), findsOneWidget);
    await tester.tap(find.text('+1 more'));
    await tester.pumpAndSettle();
    expect(find.text('Upcoming'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('tapping the card opens the booking', (tester) async {
    await start(tester, [bookingJson(checkInCode: '482913')]);
    await tester.tap(find.text('Starts in 30 min'));
    await tester.pumpAndSettle();
    expect(find.byType(BookingDetailsScreen), findsOneWidget);
  });

  testWidgets('refreshes every minute, not more', (tester) async {
    final h = await start(tester, const []);
    int reads() => h.http.requests
        .where((r) => r.queryParameters.containsKey('per_page'))
        .length;
    final first = reads();
    expect(first, 3);
    await tester.pump(const Duration(seconds: 30));
    expect(reads(), first);
    await tester.pump(const Duration(seconds: 31));
    await tester.pumpAndSettle();
    expect(reads(), first + 3);
  });

  group('Get there', () {
    Future<Harness> openGetThere(
      WidgetTester tester, {
      LocationAccess access = LocationAccess.granted,
      bool allow = true,
    }) async {
      final h = await start(tester, [bookingJson(checkInCode: '482913')]);
      h.location.permission = access;
      await tester.tap(find.text('Starts in 30 min'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Get there'),
        200,
        scrollable: find
            .descendant(
              of: find.byType(BookingDetailsScreen),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.tap(find.text('Get there'));
      await tester.pumpAndSettle();
      if (access == LocationAccess.undecided) {
        await tester.tap(find.text(allow ? 'Allow location' : 'Not now'));
        await tester.pumpAndSettle();
      }
      expect(find.byType(GetThereScreen), findsOneWidget);
      return h;
    }

    testWidgets('follows the phone, with distance, ETA and arrival', (
      tester,
    ) async {
      final h = await openGetThere(tester);
      // The fake phone starts about 4.6 km away.
      expect(find.textContaining('km away · about'), findsOneWidget);
      expect(find.textContaining('(approx.)'), findsOneWidget);
      expect(h.routeMap.lastDestination, (latitude: 12.976, longitude: 77.606));
      expect(find.text('pin Entry: Main road'), findsOneWidget);
      expect(find.text('482913'), findsOneWidget);
      expect(h.location.lastDistanceFilter, 20);

      // Within 100 m of the gate.
      h.location.moves.add((latitude: 12.9764, longitude: 77.6062));
      await tester.pumpAndSettle();
      expect(h.routeMap.lastMe, (latitude: 12.9764, longitude: 77.6062));
      expect(
        find.text("You've arrived. Show this code at the gate."),
        findsOneWidget,
      );

      await tester.tap(find.text('Start navigation'));
      await tester.pumpAndSettle();
      expect(h.directions.sent, hasLength(1));

      // Closed: the position is no longer followed.
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(h.location.moves.hasListener, isFalse);
    });

    testWidgets('permission refused: the destination and navigation stay', (
      tester,
    ) async {
      final h = await openGetThere(
        tester,
        access: LocationAccess.undecided,
        allow: false,
      );
      expect(h.location.asked, 0);
      expect(find.textContaining('distance isn'), findsOneWidget);
      expect(h.routeMap.lastMe, isNull);
      expect(find.text('pin Entry: Main road'), findsOneWidget);
      await tester.tap(find.text('Start navigation'));
      await tester.pumpAndSettle();
      expect(h.directions.sent, hasLength(1));
    });

    testWidgets('no maps app: says so', (tester) async {
      final h = await openGetThere(tester);
      h.directions.opens = false;
      await tester.tap(find.text('Start navigation'));
      await tester.pumpAndSettle();
      expect(find.textContaining("Couldn't open a maps app"), findsOneWidget);
    });
  });
}
