import 'package:app/app/app.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/harness.dart';

/// My vehicles from Profile, adding one checked with the RTO, and booking
/// for a vehicle from the review screen.
void main() {
  const lotPath = '/parking-lots/01M4JQSZSNAVTVCMS8A7AJ0WJ9';

  Future<Harness> start(WidgetTester tester) async {
    final h = Harness(
      token: validToken(),
      now: DateTime.utc(2026, 11, 2, 4, 17),
    );
    h.http.stubs['/parking-lots'] = searchJson([summaryJson()]);
    h.http.stubs[lotPath] = lotJson();
    h.http.respond(200, {'data': userJson()});
    await tester.pumpWidget(
      ProviderScope(overrides: h.overrides, child: const App()),
    );
    await tester.pumpAndSettle();
    return h;
  }

  Future<void> openVehicles(WidgetTester tester) async {
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('My vehicles'));
    await tester.pumpAndSettle();
  }

  Future<void> atReview(
    WidgetTester tester,
    Harness h, {
    String? choose,
  }) async {
    await tester.tap(find.text('MG Road Metro Parking'));
    await tester.pumpAndSettle();
    h.http
      ..respond(200, quoteJson())
      ..respond(200, availabilityJson());
    await tester.tap(find.widgetWithText(PrimaryButton, 'Book'));
    await tester.pumpAndSettle();
    expect(find.text('Which vehicle?'), findsOneWidget);
    if (choose != null) {
      await tester.tap(find.text(choose));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.widgetWithText(PrimaryButton, 'Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(PrimaryButton, 'Continue'));
    await tester.pumpAndSettle();
  }

  testWidgets('adds a vehicle whose size the RC does not give', (tester) async {
    final h = await start(tester);
    await openVehicles(tester);

    expect(find.text('No vehicles yet'), findsOneWidget);
    await tester.tap(find.widgetWithText(PrimaryButton, 'Add a vehicle'));
    await tester.pumpAndSettle();

    // Nothing typed: nothing is sent.
    await tester.tap(find.widgetWithText(PrimaryButton, 'Check and add'));
    await tester.pumpAndSettle();
    expect(find.text('Enter the vehicle number.'), findsOneWidget);

    h.http.respond(
      422,
      apiError(
        'VEHICLE_SIZE_REQUIRED',
        details: {
          'size_classes': ['compact', 'sedan', 'suv', 'large'],
        },
      ),
    );
    await tester.enterText(find.byType(TextField).first, 'ka 01 ab 1234');
    await tester.tap(find.widgetWithText(PrimaryButton, 'Check and add'));
    await tester.pumpAndSettle();

    expect(find.text('What size is your car?'), findsOneWidget);
    h.http.respond(201, {
      'data': vehicleJson(sizeClass: 'suv', sizeSource: 'customer'),
    });
    h.http.stubs['/vehicles'] = {
      'data': [vehicleJson(sizeClass: 'suv', sizeSource: 'customer')],
    };
    await tester.tap(find.text('SUV or MUV'));
    await tester.pumpAndSettle();

    final add = h.http.requests.lastWhere((r) => r.method == 'POST');
    expect(add.data, {
      'registration_number': 'KA01AB1234',
      'size_class': 'suv',
    });
    expect(
      find.text("Vehicle added. Confirmed: you're the registered owner."),
      findsOneWidget,
    );
    expect(find.text('Maruti Swift'), findsOneWidget);
    expect(find.text('Size chosen by you'), findsOneWidget);

    await tester.tap(find.widgetWithText(PrimaryButton, 'Done'));
    await tester.pumpAndSettle();
    expect(find.text('KA 01 AB 1234'), findsOneWidget);
    expect(find.text('Default'), findsOneWidget);
  });

  testWidgets('each refusal is explained in its own words', (tester) async {
    final h = await start(tester);
    await openVehicles(tester);
    await tester.tap(find.widgetWithText(PrimaryButton, 'Add a vehicle'));
    await tester.pumpAndSettle();

    for (final (code, status, words) in [
      ('VEHICLE_NOT_FOUND_AT_RTO', 422, 'The RTO has no vehicle'),
      ('VEHICLE_RC_EXPIRED', 422, 'registration has expired'),
      ('VEHICLE_ALREADY_ADDED', 409, 'already in your vehicles'),
      ('RC_CHECK_UNAVAILABLE', 503, "couldn't reach the RTO check"),
    ]) {
      h.http.respond(status, apiError(code));
      await tester.enterText(find.byType(TextField).first, 'KA01AB1234');
      await tester.tap(find.widgetWithText(PrimaryButton, 'Check and add'));
      await tester.pumpAndSettle();
      expect(find.textContaining(words), findsOneWidget, reason: code);
    }
  });

  testWidgets('removes a vehicle after asking', (tester) async {
    final h = await start(tester);
    h.http.stubs['/vehicles'] = {
      'data': [vehicleJson()],
    };
    await openVehicles(tester);

    await tester.tap(find.byTooltip('Options for KA 01 AB 1234'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove').last);
    await tester.pumpAndSettle();
    expect(find.text('Remove KA 01 AB 1234?'), findsOneWidget);

    h.http.respond(204, null);
    h.http.stubs['/vehicles'] = {'data': <Object?>[]};
    await tester.tap(find.widgetWithText(PrimaryButton, 'Remove'));
    await tester.pumpAndSettle();

    expect(h.http.requests.last.method, 'GET');
    expect(
      h.http.requests.any(
        (r) => r.method == 'DELETE' && r.path == '/vehicles/$vehicleId',
      ),
      isTrue,
    );
    expect(find.text('No vehicles yet'), findsOneWidget);
  });

  testWidgets(
    'books for the vehicle chosen first and shows it on the booking',
    (tester) async {
      final h = await start(tester);
      h.http.stubs['/vehicles'] = {
        'data': [
          vehicleJson(),
          vehicleJson(id: 'v2', number: 'KA 02 CD 5678', isDefault: false),
        ],
      };
      await atReview(tester, h, choose: 'KA 01 AB 1234');

      // Settled before the time; review only shows it.
      expect(find.text('KA 01 AB 1234 · Car'), findsOneWidget);
      expect(find.text('KA 02 CD 5678'), findsNothing);

      final booked = bookingJson()
        ..['vehicle'] = {
          'id': vehicleId,
          'registration_number': 'KA 01 AB 1234',
          'size_class': 'compact',
          'maker': 'Maruti',
          'model': 'Swift',
          'colour': 'White',
        };
      h.http.respond(201, {'data': booked});
      h.http.stubs['/bookings/$bookingId'] = {'data': booked};
      await tester.tap(find.widgetWithText(PrimaryButton, 'Book parking'));
      await tester.pumpAndSettle();

      final create = h.http.requests.lastWhere((r) => r.method == 'POST');
      expect((create.data as Map)['vehicle_id'], vehicleId);
      expect(find.text('Vehicle number KA 01 AB 1234'), findsOneWidget);
      expect(find.text('Maruti Swift, White'), findsOneWidget);
    },
  );

  testWidgets('without a vehicle the customer adds one first', (tester) async {
    final h = await start(tester);
    h.http.stubs['/vehicles'] = {'data': <Object>[]};
    await tester.tap(find.text('MG Road Metro Parking'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(PrimaryButton, 'Book'));
    await tester.pumpAndSettle();

    // The first step: no vehicle, so the way on is adding one.
    expect(find.text('Which vehicle?'), findsOneWidget);
    expect(
      find.text(
        'Add your vehicle so the gate can find your booking by its number.',
      ),
      findsOneWidget,
    );
    expect(find.widgetWithText(PrimaryButton, 'Continue'), findsNothing);
    await tester.tap(find.widgetWithText(PrimaryButton, 'Add a vehicle'));
    await tester.pumpAndSettle();

    h.http.respond(201, {'data': vehicleJson(id: 'v-new')});
    h.http.stubs['/vehicles'] = {
      'data': [vehicleJson(id: 'v-new')],
    };
    await tester.enterText(find.byType(TextField).first, 'KA01AB1234');
    await tester.tap(find.widgetWithText(PrimaryButton, 'Check and add'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(PrimaryButton, 'Done'));
    await tester.pumpAndSettle();

    // Back on the first step with the new vehicle chosen.
    expect(find.text('Which vehicle?'), findsOneWidget);
    h.http
      ..respond(200, quoteJson())
      ..respond(200, availabilityJson());
    await tester.tap(find.widgetWithText(PrimaryButton, 'Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(PrimaryButton, 'Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Review and book'), findsOneWidget);
    h.http.respond(201, {'data': bookingJson()});
    h.http.stubs['/bookings/$bookingId'] = {'data': bookingJson()};
    await tester.tap(find.widgetWithText(PrimaryButton, 'Book parking'));
    await tester.pumpAndSettle();
    final create = h.http.requests.lastWhere((r) => r.method == 'POST');
    expect((create.data as Map)['vehicle_id'], 'v-new');
  });

  testWidgets('a vehicle the API does not accept is explained at review', (
    tester,
  ) async {
    final h = await start(tester);
    h.http.stubs['/vehicles'] = {
      'data': [vehicleJson()],
    };
    await atReview(tester, h);

    h.http.respond(422, apiError('VEHICLE_NOT_VERIFIED'));
    await tester.tap(find.widgetWithText(PrimaryButton, 'Book parking'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'This booking needs a verified vehicle. Choose one of your vehicles or add one.',
      ),
      findsOneWidget,
    );
  });
}
