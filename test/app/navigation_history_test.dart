import 'dart:async';

import 'package:app/app/app.dart';
import 'package:app/app/router.dart';
import 'package:app/app/routes.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:app/features/booking/ui/booking_details_screen.dart';
import 'package:app/features/search/ui/explore_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/harness.dart';

/// Page history: finished flows leave no way back into them, pushed pages
/// go back to their list, and system back on a tab's first page goes Home
/// and then leaves the app on a second press.
void main() {
  Future<Harness> start(WidgetTester tester) async {
    final h = Harness(
      token: validToken(),
      now: DateTime.utc(2026, 11, 2, 4, 17),
    );
    h.http.stubs['/parking-lots'] = searchJson([summaryJson()]);
    h.http.stubs['/parking-lots/01M4JQSZSNAVTVCMS8A7AJ0WJ9'] = lotJson();
    h.http.stubs['/vehicles'] = {
      'data': [vehicleJson()],
    };
    h.http.stubs['/bookings'] = bookingsJson([bookingJson()]);
    h.http.respond(200, {'data': userJson()});
    await tester.pumpWidget(
      ProviderScope(overrides: h.overrides, child: const App()),
    );
    await tester.pumpAndSettle();
    return h;
  }

  Future<void> book(WidgetTester tester, Harness h) async {
    await tester.tap(find.text('MG Road Metro Parking'));
    await tester.pumpAndSettle();
    h.http
      ..respond(200, quoteJson())
      ..respond(200, availabilityJson());
    await tester.tap(find.widgetWithText(PrimaryButton, 'Book'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(PrimaryButton, 'Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(PrimaryButton, 'Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Review and book'), findsOneWidget);
    h.http.respond(201, {'data': bookingJson()});
    h.http.stubs['/bookings/$bookingId'] = {'data': bookingJson()};
    await tester.tap(find.widgetWithText(PrimaryButton, 'Book parking'));
    await tester.pumpAndSettle();
    expect(find.byType(BookingDetailsScreen), findsOneWidget);
  }

  Future<void> systemBack(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  testWidgets('after booking, Explore opens on Home at the first tap', (
    tester,
  ) async {
    final h = await start(tester);
    await book(tester, h);

    await tester.tap(find.text('Explore'));
    await tester.pumpAndSettle();
    expect(find.byType(ExploreScreen), findsOneWidget);
    expect(find.text('Review and book'), findsNothing);
    expect(find.text('Find parking'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('back from the new booking goes to the list, not review', (
    tester,
  ) async {
    final h = await start(tester);
    await book(tester, h);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(BookingDetailsScreen), findsNothing);
    expect(find.text('Review and book'), findsNothing);
    expect(find.text('Upcoming'), findsOneWidget);

    // System back on the Bookings list goes Home, never into the form.
    await systemBack(tester);
    expect(find.byType(ExploreScreen), findsOneWidget);
    expect(find.text('Review and book'), findsNothing);
  });

  testWidgets('a booking opened from a notification backs to its list', (
    tester,
  ) async {
    final h = await start(tester);
    h.http.stubs['/bookings/$bookingId'] = {'data': bookingJson()};
    final context = tester.element(find.byType(ExploreScreen));
    // As a notification tap does (push_registration.dart).
    ProviderScope.containerOf(
      context,
    ).read(routerProvider).go(Routes.booking(bookingId));
    await tester.pumpAndSettle();
    expect(find.byType(BookingDetailsScreen), findsOneWidget);

    await systemBack(tester);
    expect(find.byType(BookingDetailsScreen), findsNothing);
    expect(find.text('Upcoming'), findsOneWidget);
    expect(h.exits, 0);
  });

  testWidgets('back on a tab other than Home goes Home first', (tester) async {
    final h = await start(tester);
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    expect(find.byType(ExploreScreen), findsNothing);

    await systemBack(tester);
    expect(find.byType(ExploreScreen), findsOneWidget);
    expect(find.text('Press back again to exit'), findsNothing);
    expect(h.exits, 0);
  });

  testWidgets('on Home, back twice within 2 seconds leaves the app', (
    tester,
  ) async {
    final h = await start(tester);

    await systemBack(tester);
    expect(find.text('Press back again to exit'), findsOneWidget);
    expect(h.exits, 0);

    // Too late: it asks again.
    h.now = h.now.add(const Duration(seconds: 3));
    await systemBack(tester);
    expect(h.exits, 0);

    h.now = h.now.add(const Duration(seconds: 1));
    await systemBack(tester);
    expect(h.exits, 1);
  });

  testWidgets('back closes a sheet before anything else', (tester) async {
    final h = await start(tester);
    final context = tester.element(find.byType(ExploreScreen));
    unawaited(
      showModalBottomSheet<void>(
        context: context,
        builder: (_) => const Text('A sheet'),
      ),
    );
    await tester.pumpAndSettle();
    await systemBack(tester);
    expect(find.text('A sheet'), findsNothing);
    expect(find.text('Press back again to exit'), findsNothing);
    expect(h.exits, 0);
  });
}
