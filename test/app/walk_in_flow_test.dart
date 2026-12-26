import 'package:app/app/app.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/harness.dart';

/// Walk-ins and occupancy at the gate: parked by the owner or an attendant
/// without the app, checked out with cash or UPI, and shown in Bookings.
void main() {
  const lot = '/owner/parking-lots/$facilityId';

  Future<void> start(
    WidgetTester tester,
    Harness h, {
    List<String> roles = const ['customer', 'owner'],
  }) async {
    // A tall phone, so the gate's cards and the sheets fit without
    // scrolling between steps.
    await tester.binding.setSurfaceSize(const Size(800, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    h.http.respond(200, {'data': userJson(roles: roles)});
    await tester.pumpWidget(
      ProviderScope(overrides: h.overrides, child: const App()),
    );
    await tester.pumpAndSettle();
  }

  List<RequestOptions> writes(Harness h) =>
      h.http.requests.where((r) => r.method != 'GET').toList();

  Finder inSheet(Finder finder) =>
      find.descendant(of: find.byType(BottomSheet), matching: finder);

  /// A live facility, open on its page, with one walk-in parked.
  Future<Harness> atLiveFacility(WidgetTester tester) async {
    final h = Harness(token: validToken());
    h.http.stubs['/owner/bookings'] = pageJson(const []);
    final facility = facilityJson(
      status: 'approved',
      withPool: true,
      withHours: true,
    );
    h.http.stubs['/owner/parking-lots'] = pageJson([facility['data']]);
    h.http.stubs[lot] = facility;
    h.http.stubs['$lot/occupancy'] = occupancyJson(
      lotId: facilityId,
      capacity: 40,
      parkedApp: 12,
      parkedWalkIn: 3,
      bookedUpcoming: 5,
    );
    h.http.stubs['$lot/walk-ins'] = pageJson([walkInJson()]);
    await start(tester, h);
    await tester.tap(find.text('Facilities'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('MG Road Metro Parking'));
    await tester.pumpAndSettle();
    return h;
  }

  testWidgets('a live facility shows how full it is', (tester) async {
    await atLiveFacility(tester);

    expect(find.text('Occupancy now'), findsOneWidget);
    expect(find.text('Free now'), findsOneWidget);
    expect(find.text('25'), findsOneWidget);
    expect(find.text('15'), findsOneWidget);
    expect(find.text('12 app · 3 walk-in'), findsOneWidget);
    expect(find.text('Arriving in 2 h'), findsOneWidget);
    expect(find.text('40'), findsOneWidget);
    expect(find.text('25 free of 40 · 15 parked · 5 arriving'), findsOneWidget);
    // The walk-in parked at 3:15 UTC, read at 4:00.
    expect(find.text('Parked walk-ins (1)'), findsOneWidget);
    expect(find.text('Parked for 45 min'), findsOneWidget);
    expect(find.text('Keys with the attendant'), findsOneWidget);
  });

  testWidgets('a full facility says so, in words', (tester) async {
    final h = Harness(token: validToken());
    h.http.stubs['/owner/bookings'] = pageJson(const []);
    final facility = facilityJson(status: 'approved', withPool: true);
    h.http.stubs['/owner/parking-lots'] = pageJson([facility['data']]);
    h.http.stubs[lot] = facility;
    h.http.stubs['$lot/occupancy'] = occupancyJson(capacity: 10, parkedApp: 10);
    await start(tester, h);
    await tester.tap(find.text('Facilities'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('MG Road Metro Parking'));
    await tester.pumpAndSettle();

    expect(find.text('Full'), findsOneWidget);
    expect(find.text('No walk-ins parked right now.'), findsOneWidget);
  });

  testWidgets('the owner parks a walk-in, then checks it out with UPI', (
    tester,
  ) async {
    final h = await atLiveFacility(tester);
    final occupancyReads = h.http.requests
        .where((r) => r.path == '$lot/occupancy')
        .length;

    await tester.tap(find.widgetWithText(PrimaryButton, 'Park a walk-in'));
    await tester.pumpAndSettle();
    expect(inSheet(find.text('Car · 25 free')), findsOneWidget);

    // Nothing typed: nothing is sent.
    await tester.tap(
      inSheet(find.widgetWithText(PrimaryButton, 'Park a walk-in')),
    );
    await tester.pumpAndSettle();
    expect(inSheet(find.text('Enter the vehicle number.')), findsOneWidget);
    expect(writes(h), isEmpty);

    await tester.enterText(inSheet(find.byType(TextField)).first, 'ka 05 mn 1');
    await tester.enterText(inSheet(find.byType(TextField)).last, 'Blue van');
    h.http.respond(201, {'data': walkInJson(plate: 'KA05MN1')});
    await tester.tap(
      inSheet(find.widgetWithText(PrimaryButton, 'Park a walk-in')),
    );
    await tester.pumpAndSettle();

    final park = writes(h).single;
    expect(park.path, '$lot/walk-ins');
    expect(park.headers['Idempotency-Key'], isNotNull);
    expect(park.data, {
      'vehicle_number': 'KA05MN1',
      'vehicle_type': 'car',
      'note': 'Blue van',
    });
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.text('KA05MN1 parked.'), findsOneWidget);
    // Read again after the walk-in came in.
    expect(
      h.http.requests.where((r) => r.path == '$lot/occupancy').length,
      greaterThan(occupancyReads),
    );

    // Check out, once the confirmation has gone.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.widgetWithText(SecondaryButton, 'Check out'),
    );
    await tester.tap(find.widgetWithText(SecondaryButton, 'Check out'));
    await tester.pumpAndSettle();
    expect(inSheet(find.text('Check out KA01AB1234')), findsOneWidget);
    await tester.tap(inSheet(find.text('UPI to owner')));
    await tester.pumpAndSettle();

    h.http.respond(200, {
      'data': walkInJson(
        status: 'completed',
        checkedOutAt: '2026-11-02T04:00:00Z',
        total: '60.00',
      ),
      'meta': {
        'amount': '60.00',
        'currency': 'INR',
        'payment_method': 'upi_to_owner',
        'receipt_reference': 'RC-000123',
      },
    });
    await tester.tap(inSheet(find.widgetWithText(PrimaryButton, 'Check out')));
    await tester.pumpAndSettle();

    final out = writes(h).last;
    expect(out.path, '/owner/walk-ins/$walkInId/check-out');
    expect(out.headers['Idempotency-Key'], isNotNull);
    expect(out.data, {'method': 'upi_to_owner'});
    expect(inSheet(find.text('Receipt')), findsWidgets);
    expect(inSheet(find.text('Collect by UPI to owner')), findsOneWidget);
    expect(inSheet(find.text('₹60.00')), findsOneWidget);
    expect(inSheet(find.text('RC-000123')), findsOneWidget);

    await tester.tap(inSheet(find.widgetWithText(PrimaryButton, 'Done')));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a full facility refuses the walk-in, in words', (tester) async {
    final h = await atLiveFacility(tester);
    await tester.tap(find.widgetWithText(PrimaryButton, 'Park a walk-in'));
    await tester.pumpAndSettle();
    await tester.enterText(inSheet(find.byType(TextField)).first, 'KA05MN1');

    h.http.respond(409, apiError('SLOT_UNAVAILABLE'));
    await tester.tap(
      inSheet(find.widgetWithText(PrimaryButton, 'Park a walk-in')),
    );
    await tester.pumpAndSettle();
    expect(
      inSheet(
        find.text("There's no free space for this vehicle type right now."),
      ),
      findsOneWidget,
    );

    h.http.respond(409, apiError('VEHICLE_ALREADY_BOOKED'));
    await tester.ensureVisible(
      inSheet(find.widgetWithText(PrimaryButton, 'Park a walk-in')),
    );
    await tester.tap(
      inSheet(find.widgetWithText(PrimaryButton, 'Park a walk-in')),
    );
    await tester.pumpAndSettle();
    expect(
      inSheet(find.textContaining('already has a booking here')),
      findsOneWidget,
    );
  });

  testWidgets('a walk-in already checked out is explained', (tester) async {
    final h = await atLiveFacility(tester);
    await tester.ensureVisible(
      find.widgetWithText(SecondaryButton, 'Check out'),
    );
    await tester.tap(find.widgetWithText(SecondaryButton, 'Check out'));
    await tester.pumpAndSettle();

    h.http.respond(409, apiError('ALREADY_CHECKED_OUT'));
    await tester.tap(inSheet(find.widgetWithText(PrimaryButton, 'Check out')));
    await tester.pumpAndSettle();
    expect(
      inSheet(find.text('This walk-in has already been checked out.')),
      findsOneWidget,
    );
    expect(inSheet(find.widgetWithText(PrimaryButton, 'Done')), findsOneWidget);
  });

  testWidgets('owner bookings mark walk-ins and filter by them', (
    tester,
  ) async {
    final h = Harness(token: validToken());
    h.http.stubs['/owner/bookings'] = pageJson([
      walkInJson(status: 'completed', checkedOutAt: '2026-11-02T04:00:00Z'),
    ]);
    await start(tester, h);

    // The filter chip and the badge on the card.
    expect(find.text('Walk-in'), findsNWidgets(2));
    await tester.tap(find.text('Walk-in').first);
    await tester.pumpAndSettle();

    final listed = h.http.requests.lastWhere(
      (r) => r.path == '/owner/bookings',
    );
    expect(listed.queryParameters['filter[source]'], 'walk_in');
  });

  testWidgets('an attendant parks a walk-in from the gate and sees occupancy', (
    tester,
  ) async {
    final h = Harness(token: validToken());
    h.http.stubs['/gate/facilities'] = {
      'data': [
        {'id': facilityId, 'name': 'MG Road Metro Parking'},
      ],
    };
    h.http.stubs['/gate/facilities/$facilityId/parked'] = pageJson(const []);
    h.http.stubs['$lot/occupancy'] = occupancyJson(capacity: 20, parkedApp: 4);
    await start(tester, h, roles: const ['customer']);

    // Gate mode opens on the gate: free spaces at the top, and a big
    // button for a car without a booking among the scan buttons.
    expect(find.text('Ready for the next car'), findsOneWidget);
    expect(find.text('16 of 20 spaces free'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing);
    await tester.tap(find.text('Car without a booking (walk-in)'));
    await tester.pumpAndSettle();
    expect(inSheet(find.text('Car · 16 free')), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    // The free spaces open Inside, with the full counts.
    await tester.tap(find.text('16 of 20 spaces free'));
    await tester.pumpAndSettle();
    expect(find.text('Occupancy now'), findsOneWidget);
    expect(find.text('16'), findsOneWidget);
    // Walk-in is there on Inside too.
    expect(
      find.widgetWithText(FloatingActionButton, 'Walk-in'),
      findsOneWidget,
    );
  });
}
