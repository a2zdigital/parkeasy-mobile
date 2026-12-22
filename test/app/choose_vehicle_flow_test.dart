import 'dart:async';

import 'package:app/app/app.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:app/core/widgets/app_filter_chip.dart';
import 'package:app/core/widgets/submit_error_banner.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/harness.dart';

/// Booking starts with the vehicle: its type decides the spaces, a
/// vehicle that cannot book is shown with the reason, and a refusal on
/// review is shown where the customer is looking.
void main() {
  const lotPath = '/parking-lots/01M4JQSZSNAVTVCMS8A7AJ0WJ9';

  Map<String, dynamic> carsOnly() {
    final lot = lotJson();
    final data = lot['data']! as Map<String, dynamic>;
    data['pools'] = [(data['pools'] as List).first];
    return lot;
  }

  Map<String, dynamic> twoWheeler() => vehicleJson(
    id: 'v-bike',
    number: 'KA 05 XY 9876',
    sizeClass: 'two_wheeler',
    vehicleType: 'two_wheeler',
  );

  Future<Harness> atVehicleStep(
    WidgetTester tester, {
    required List<Object> vehicles,
    Map<String, dynamic>? lot,
  }) async {
    final h = Harness(
      token: validToken(),
      now: DateTime.utc(2026, 11, 2, 4, 17),
    );
    h.http.stubs['/parking-lots'] = searchJson([summaryJson()]);
    h.http.stubs[lotPath] = lot ?? lotJson();
    h.http.stubs['/vehicles'] = {'data': vehicles};
    h.http.respond(200, {'data': userJson()});
    await tester.pumpWidget(
      ProviderScope(overrides: h.overrides, child: const App()),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('MG Road Metro Parking'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(PrimaryButton, 'Book'));
    await tester.pumpAndSettle();
    expect(find.text('Which vehicle?'), findsOneWidget);
    return h;
  }

  PrimaryButton button(WidgetTester tester, String label) =>
      tester.widget<PrimaryButton>(find.widgetWithText(PrimaryButton, label));

  testWidgets(
    'a two-wheeler-only customer is told at once the facility takes cars only',
    (tester) async {
      final h = await atVehicleStep(
        tester,
        vehicles: [twoWheeler()],
        lot: carsOnly(),
      );

      expect(
        find.textContaining("This facility doesn't take two-wheelers."),
        findsOneWidget,
      );
      // Nothing to continue with, and no price was asked for.
      expect(button(tester, 'Continue').onPressed, isNull);
      expect(
        h.http.requests.where((r) => r.path == '/bookings/quote'),
        isEmpty,
      );
    },
  );

  testWidgets('the only vehicle that can book is chosen already', (
    tester,
  ) async {
    final h = await atVehicleStep(
      tester,
      vehicles: [
        vehicleJson(),
        vehicleJson(id: 'v-rc', number: 'KA 02 CD 5678', rcVerified: false),
      ],
    );

    final chosen = tester.getSemantics(
      find
          .ancestor(
            of: find.text('KA 01 AB 1234'),
            matching: find.byType(Semantics),
          )
          .first,
    );
    expect(chosen.flagsCollection.isChecked, isTrue);
    expect(button(tester, 'Continue').onPressed, isNotNull);

    h.http
      ..respond(200, quoteJson())
      ..respond(200, availabilityJson());
    await tester.tap(find.widgetWithText(PrimaryButton, 'Continue'));
    await tester.pumpAndSettle();
    // Still shown on the next step, with a way back to change it.
    expect(find.text('KA 01 AB 1234 · Car'), findsOneWidget);
    expect(find.widgetWithText(TextAction, 'Change'), findsOneWidget);
  });

  testWidgets('a vehicle that cannot book is disabled with its reason', (
    tester,
  ) async {
    await atVehicleStep(
      tester,
      vehicles: [
        vehicleJson(rcVerified: false, isDefault: false, number: 'KA 02 RC 1'),
        vehicleJson(
          id: 'v-blocked',
          number: 'KA 03 BL 2',
          blocked: true,
          isDefault: false,
        ),
        vehicleJson(
          id: 'v-ask',
          number: 'KA 04 AS 3',
          relationship: null,
          ownerNameMatched: false,
          relationshipRequired: true,
          isDefault: false,
        ),
      ],
    );

    expect(
      find.textContaining("registration (RC) isn't verified"),
      findsOneWidget,
    );
    expect(find.textContaining('Blocked by our team'), findsOneWidget);
    expect(find.textContaining("Tell us whether it's yours"), findsOneWidget);
    expect(find.widgetWithText(TextAction, 'Manage vehicles'), findsWidgets);
    expect(
      find.widgetWithText(TextAction, 'Confirm this vehicle'),
      findsOneWidget,
    );
    expect(
      find.text(
        'None of your vehicles can be booked here yet. Fix one below or add another.',
      ),
      findsOneWidget,
    );

    // Tapping one does not choose it.
    await tester.tap(find.text('KA 02 RC 1'));
    await tester.pumpAndSettle();
    expect(button(tester, 'Continue').onPressed, isNull);
  });

  testWidgets('the vehicle type is not a separate choice', (tester) async {
    final h = await atVehicleStep(tester, vehicles: [twoWheeler()]);
    h.http
      ..respond(200, quoteJson())
      ..respond(200, availabilityJson());
    await tester.tap(find.widgetWithText(PrimaryButton, 'Continue'));
    await tester.pumpAndSettle();

    // The facility takes cars and two-wheelers; only the vehicle's own
    // type is priced, and there is nothing to switch it to a car.
    expect(find.byType(AppFilterChip), findsNothing);
    expect(find.text('Car'), findsNothing);
    expect(find.text('KA 05 XY 9876 · Two wheeler'), findsOneWidget);
    final quote = h.http.requests.firstWhere(
      (r) => r.path == '/bookings/quote',
    );
    expect((quote.data as Map)['vehicle_type'], 'two_wheeler');
  });

  Future<Harness> atReview(WidgetTester tester) async {
    final h = await atVehicleStep(tester, vehicles: [vehicleJson()]);
    h.http
      ..respond(200, quoteJson())
      ..respond(200, availabilityJson());
    await tester.tap(find.widgetWithText(PrimaryButton, 'Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(PrimaryButton, 'Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Review and book'), findsOneWidget);
    return h;
  }

  testWidgets('a refused booking is shown above Book, without scrolling', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final h = await atReview(tester);

    h.http.respond(422, apiError('VEHICLE_TYPE_NOT_SUPPORTED'));
    await tester.tap(find.widgetWithText(PrimaryButton, 'Book parking'));
    await tester.pumpAndSettle();

    const message = 'This facility has no spaces for that vehicle type.';
    expect(find.byType(SubmitErrorBanner), findsOneWidget);
    // On screen as it is, no scrolling: it can be tapped where it is.
    expect(find.text(message).hitTestable(), findsOneWidget);
    final banner = tester.getRect(find.byType(SubmitErrorBanner));
    final book = tester.getRect(
      find.widgetWithText(PrimaryButton, 'Book parking'),
    );
    expect(banner.bottom, lessThanOrEqualTo(book.top));
    expect(banner.top, greaterThanOrEqualTo(0));
    expect(
      find.widgetWithText(TextAction, 'Change vehicle').hitTestable(),
      findsOneWidget,
    );
  });

  testWidgets('Book shows it is working until the answer comes', (
    tester,
  ) async {
    final h = await atReview(tester);
    final release = Completer<void>();
    h.http.respondLater(409, apiError('SLOT_UNAVAILABLE'), release: release);
    await tester.tap(find.widgetWithText(PrimaryButton, 'Book parking'));
    await tester.pump();

    expect(button(tester, 'Book parking').isLoading, isTrue);

    release.complete();
    await tester.pumpAndSettle();
    expect(button(tester, 'Book parking').isLoading, isFalse);
    expect(
      find
          .text(
            'The last space for this time was just taken. Choose another time or facility.',
          )
          .hitTestable(),
      findsOneWidget,
    );
  });
}
