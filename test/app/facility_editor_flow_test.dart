import 'package:app/app/app.dart';
import 'package:app/app/routes.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../support/fakes.dart';
import '../support/harness.dart';

/// An owner creates a facility, gives it spaces and hours, and submits it,
/// through the real router and screens.
void main() {
  const list = '/owner/parking-lots';
  const path = '$list/$facilityId';

  Future<Harness> atFacilities(WidgetTester tester) async {
    final h = Harness(token: validToken());
    h.http.stubs['/owner/bookings'] = pageJson(const []);
    h.http.stubs[list] = pageJson(const []);
    h.http.stubs['/owner/parking-lot-options'] = optionsJson();
    h.http.stubs['/places/search'] = {'data': <Object>[]};
    h.http.respond(200, {
      'data': userJson(roles: ['customer', 'owner']),
    });
    await tester.pumpWidget(
      ProviderScope(overrides: h.overrides, child: const App()),
    );
    await tester.pumpAndSettle();
    expect(find.text('Requests'), findsOneWidget);
    await tester.tap(find.text('Facilities'));
    await tester.pumpAndSettle();
    return h;
  }

  List<RequestOptions> writes(Harness h) =>
      h.http.requests.where((r) => r.method != 'GET').toList();

  Future<void> fill(WidgetTester tester, String label, String value) async {
    final field = find.descendant(
      of: find.bySemanticsLabel(label),
      matching: find.byType(TextField),
    );
    await tester.ensureVisible(field);
    await tester.enterText(field, value);
  }

  /// Street, then the PIN code, which fills the state and the city.
  Future<void> fillAddress(WidgetTester tester) async {
    await fill(tester, 'Street address', '12 MG Road');
    await fill(tester, 'PIN code', '560001');
    await tester.pumpAndSettle();
  }

  /// Opens the map at the PIN code's area, moves it once, and confirms.
  Future<void> pinOnMap(WidgetTester tester, Harness h) async {
    h.http.stubs['/places/search'] = {
      'data': [
        {
          'id': 'mg-road',
          'name': '12 MG Road',
          'address': '12 MG Road, Bengaluru, Karnataka 560001, India',
          'latitude': 12.9756,
          'longitude': 77.605,
        },
      ],
    };
    final pin = find.text("Pin your facility's entrance");
    await tester.ensureVisible(pin);
    await tester.pumpAndSettle();
    await tester.tap(pin);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(FakeMapView.surface));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(PrimaryButton, 'Confirm location'));
    await tester.pumpAndSettle();
  }

  testWidgets('creates a facility, sets it up and submits it for review', (
    tester,
  ) async {
    final h = await atFacilities(tester);
    expect(find.text('No facilities yet'), findsOneWidget);

    await tester.tap(find.widgetWithText(SecondaryButton, 'Add facility'));
    await tester.pumpAndSettle();
    expect(find.text('New facility'), findsOneWidget);

    // An empty form says what is missing and sends nothing.
    await tester.tap(find.widgetWithText(PrimaryButton, 'Create facility'));
    await tester.pumpAndSettle();
    expect(find.text('This is needed.'), findsWidgets);
    expect(writes(h), isEmpty);

    await fill(tester, 'Facility name', 'MG Road Metro Parking');
    await fillAddress(tester);
    await pinOnMap(tester, h);
    await tester.ensureVisible(find.text('I own it'));
    await tester.tap(find.text('I own it'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.text(
        "New bookings are approved automatically. The customer's selected payment method determines whether payment is due online or at the facility.",
      ),
    );
    await tester.ensureVisible(find.text('CCTV'));
    await tester.tap(find.text('CCTV'));
    await tester.pumpAndSettle();

    h.http.respond(201, facilityJson());
    h.http.stubs[path] = facilityJson();
    await tester.tap(find.widgetWithText(PrimaryButton, 'Create facility'));
    await tester.pumpAndSettle();

    final created = writes(h).single;
    expect(created.path, list);
    expect(created.data, {
      'name': 'MG Road Metro Parking',
      'address_line': '12 MG Road',
      'city': 'Bengaluru',
      'state': 'Karnataka',
      'postal_code': '560001',
      'latitude': 12.9766,
      'longitude': 77.606,
      'booking_mode': 'instant',
      'accepts_online_payment': true,
      'accepts_onsite_payment': true,
      'amenities': ['cctv'],
      'control_type': 'own',
    });

    // The new draft goes straight on to the first step still to do (with
    // no progress from the API, its details); back is the guided set-up.
    expect(find.text('Set up your facility'), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Set up your facility'), findsOneWidget);
    expect(find.text('1. Details and address'), findsOneWidget);

    // The facility's own page says what is still missing.
    GoRouter.of(
      tester.element(find.text('Set up your facility')),
    ).go(Routes.ownerFacility(facilityId));
    await tester.pumpAndSettle();
    expect(find.textContaining('This facility is a draft'), findsOneWidget);
    expect(
      find.text('Add at least one vehicle type with a rate.'),
      findsOneWidget,
    );

    // Spaces and rates.
    await tester.tap(find.text('Add a vehicle type'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(PrimaryButton, 'Save'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a whole number from 1.'), findsOneWidget);
    expect(find.text('Set at least one rate.'), findsOneWidget);

    await fill(tester, 'Number of spaces', '40');
    await fill(tester, 'Rate per hour (₹)', '40');
    final pool = (lotJson()['data']! as Map)['pools'] as List<Object?>;
    h.http
      ..respond(201, {'data': pool.first})
      ..respond(200, {'data': pool.first});
    h.http.stubs[path] = facilityJson(withPool: true);
    await tester.tap(find.widgetWithText(PrimaryButton, 'Save'));
    await tester.pumpAndSettle();

    expect(find.text('40 spaces'), findsOneWidget);
    expect(find.text('₹40.00 / hour'), findsOneWidget);

    // Opening hours.
    await tester.dragUntilVisible(
      find.text('Opening hours are not set.'),
      find.byType(ListView).last,
      const Offset(0, -200),
    );
    await tester.tap(find.widgetWithText(TextButton, 'Edit').last);
    await tester.pumpAndSettle();
    expect(find.text('Monday'), findsOneWidget);
    await tester.tap(find.text('Open 24 hours every day'));
    h.http.respond(200, {'data': <String, Object?>{}});
    h.http.stubs[path] = facilityJson(withPool: true, withHours: true);
    await tester.tap(find.widgetWithText(PrimaryButton, 'Save'));
    await tester.pumpAndSettle();

    final hours = writes(h).last;
    expect(hours.path, '$path/operating-hours');
    expect((hours.data as Map)['hours'], hasLength(7));

    // Submit.
    h.http.respond(200, {'data': <String, Object?>{}});
    h.http.stubs[path] = facilityJson(
      status: 'pending',
      withPool: true,
      withHours: true,
    );
    await tester.tap(find.widgetWithText(PrimaryButton, 'Submit for review'));
    await tester.pumpAndSettle();

    expect(writes(h).last.path, '$path/submit');
    expect(find.textContaining('Sent for review'), findsOneWidget);
    expect(find.text('Submit for review'), findsNothing);
    expect(find.text('Add a vehicle type'), findsNothing, reason: 'locked');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'an incomplete facility cannot be submitted, and says what it needs',
    (tester) async {
      final h = await atFacilities(tester);
      h.http.stubs[list] = pageJson([facilityJson()['data']]);
      h.http.stubs[path] = facilityJson();
      await tester.drag(find.byType(ListView).last, const Offset(0, 300));
      await tester.pumpAndSettle();
      await tester.tap(find.text('MG Road Metro Parking'));
      await tester.pumpAndSettle();

      h.http.respond(409, {
        'error': {'code': 'PARKING_LOT_INCOMPLETE', 'message': 'Incomplete.'},
      });
      await tester.tap(find.widgetWithText(PrimaryButton, 'Submit for review'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Not ready to submit yet'), findsOneWidget);
      expect(
        find.widgetWithText(PrimaryButton, 'Submit for review'),
        findsOneWidget,
      );
    },
  );

  testWidgets('the API validation is shown on the field it names', (
    tester,
  ) async {
    final h = await atFacilities(tester);
    await tester.tap(find.widgetWithText(SecondaryButton, 'Add facility'));
    await tester.pumpAndSettle();

    await fill(tester, 'Facility name', 'AB');
    await fillAddress(tester);
    await pinOnMap(tester, h);
    await tester.ensureVisible(find.text('I own it'));
    await tester.tap(find.text('I own it'));
    await tester.pumpAndSettle();
    h.http.respond(422, {
      'error': {
        'code': 'VALIDATION_FAILED',
        'message': 'Invalid.',
        'details': {
          'name': ['The name field must be at least 3 characters.'],
        },
      },
    });
    await tester.tap(find.widgetWithText(PrimaryButton, 'Create facility'));
    await tester.pumpAndSettle();

    expect(
      find.text('The name field must be at least 3 characters.'),
      findsOneWidget,
    );
    expect(find.text('New facility'), findsOneWidget);
  });

  Future<void> openFacility(WidgetTester tester, Harness h) async {
    await tester.drag(find.byType(ListView).last, const Offset(0, 300));
    await tester.pumpAndSettle();
    await tester.tap(find.text('MG Road Metro Parking'));
    await tester.pumpAndSettle();
  }

  Future<void> confirmIn(WidgetTester tester, String label) async {
    await tester.tap(
      find.descendant(of: find.byType(Dialog), matching: find.text(label)),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('a draft can be deleted after confirming', (tester) async {
    final h = await atFacilities(tester);
    h.http.stubs[list] = pageJson([facilityJson()['data']]);
    h.http.stubs[path] = facilityJson();
    await openFacility(tester, h);
    expect(find.text('Pause bookings'), findsNothing);

    await tester.dragUntilVisible(
      find.text('Delete draft'),
      find.byType(ListView).last,
      const Offset(0, -200),
    );
    await tester.ensureVisible(find.text('Delete draft'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete draft'));
    await tester.pumpAndSettle();
    expect(find.text('Delete this draft?'), findsOneWidget);

    h.http.respond(204, <String, Object?>{});
    h.http.stubs[list] = pageJson(const []);
    await confirmIn(tester, 'Delete draft');

    final deleted = writes(h).single;
    expect(deleted.method, 'DELETE');
    expect(deleted.path, path);
    expect(find.text('No facilities yet'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a live facility can be paused and resumed', (tester) async {
    final h = await atFacilities(tester);
    final live = facilityJson(
      status: 'approved',
      withPool: true,
      withHours: true,
    );
    h.http.stubs[list] = pageJson([live['data']]);
    h.http.stubs[path] = live;
    await openFacility(tester, h);
    expect(find.text('Delete draft'), findsNothing);

    await tester.dragUntilVisible(
      find.text('Pause bookings'),
      find.byType(ListView).last,
      const Offset(0, -200),
    );
    await tester.ensureVisible(find.text('Pause bookings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pause bookings'));
    await tester.pumpAndSettle();
    h.http.respond(
      200,
      facilityJson(
        status: 'approved',
        withPool: true,
        withHours: true,
        paused: true,
      ),
    );
    await confirmIn(tester, 'Pause bookings');

    expect(writes(h).last.path, '$path/pause');
    expect(find.textContaining('Paused.'), findsOneWidget);

    h.http.respond(200, live);
    await tester.dragUntilVisible(
      find.text('Resume bookings'),
      find.byType(ListView).last,
      const Offset(0, -200),
    );
    await tester.ensureVisible(find.text('Resume bookings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Resume bookings'));
    await tester.pumpAndSettle();

    expect(writes(h).last.path, '$path/resume');
    expect(find.textContaining('Live.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('clearing a rate stops offering it', (tester) async {
    final h = await atFacilities(tester);
    final facility = facilityJson(withPool: true);
    h.http.stubs[list] = pageJson([facility['data']]);
    h.http.stubs[path] = facility;
    await openFacility(tester, h);

    await tester.tap(find.text('40 spaces'));
    await tester.pumpAndSettle();
    await fill(tester, 'Rate per day (₹)', '');
    h.http.respond(200, <String, Object?>{'data': <String, Object?>{}});
    await tester.tap(find.widgetWithText(PrimaryButton, 'Save'));
    await tester.pumpAndSettle();

    final ended = writes(h).single;
    expect(ended.method, 'DELETE');
    expect(ended.path, '/owner/pools/01M4JQSZT0000000000000POOL/rates/daily');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a car pool sets the largest car it takes', (tester) async {
    final h = await atFacilities(tester);
    final facility = facilityJson(withPool: true);
    h.http.stubs[list] = pageJson([facility['data']]);
    h.http.stubs[path] = facility;
    await openFacility(tester, h);

    await tester.tap(find.text('40 spaces'));
    await tester.pumpAndSettle();
    expect(find.text('Largest vehicle'), findsOneWidget);
    final large = find.text('Large (9 seats or more)');
    await tester.ensureVisible(large);
    await tester.pumpAndSettle();
    await tester.tap(large);
    await tester.pumpAndSettle();
    h.http.respond(200, <String, Object?>{'data': <String, Object?>{}});
    await tester.tap(find.widgetWithText(PrimaryButton, 'Save'));
    await tester.pumpAndSettle();

    final changed = writes(h).single;
    expect(changed.method, 'PATCH');
    expect(changed.path, '/owner/pools/01M4JQSZT0000000000000POOL');
    expect(changed.data, {'largest_vehicle_size': 'large'});
  });

  testWidgets('a refused delete is explained and the facility stays', (
    tester,
  ) async {
    final h = await atFacilities(tester);
    h.http.stubs[list] = pageJson([facilityJson()['data']]);
    h.http.stubs[path] = facilityJson();
    await openFacility(tester, h);

    await tester.dragUntilVisible(
      find.text('Delete draft'),
      find.byType(ListView).last,
      const Offset(0, -200),
    );
    await tester.ensureVisible(find.text('Delete draft'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete draft'));
    await tester.pumpAndSettle();
    h.http.respond(409, {
      'error': {'code': 'INVALID_REVIEW_STATE', 'message': 'Not a draft.'},
    });
    await confirmIn(tester, 'Delete draft');

    expect(find.textContaining('in review'), findsWidgets);
    expect(find.text('MG Road Metro Parking'), findsWidgets);
  });

  testWidgets('finding a booking by its reference at the gate', (tester) async {
    final h = Harness(token: validToken());
    h.http.stubs['/owner/bookings'] = pageJson([bookingJson()]);
    h.http.respond(200, {
      'data': userJson(roles: ['customer', 'owner']),
    });
    await tester.pumpWidget(
      ProviderScope(overrides: h.overrides, child: const App()),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'bk-k2m5xcn4');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();

    final query = h.http.requests
        .lastWhere((r) => r.path == '/owner/bookings')
        .uri
        .queryParameters;
    expect(query['filter[reference]'], 'BK-K2M5XCN4');
    expect(query.containsKey('filter[status]'), isFalse);
    expect(find.text('Requests'), findsNothing);
  });
}
