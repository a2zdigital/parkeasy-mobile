import 'dart:convert';

import 'package:app/app/app.dart';
import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/harness.dart';

/// Gate mode: a gate attendant opens into their own area (an owner
/// switches to it from Profile):
/// the gate, the vehicles inside, the bookings arriving and a short
/// profile, with nothing of the customer's.
void main() {
  const userId = '01M4JQSZSNAVTVCMS8A7AJ0USR';
  const secondLot = '01M4JQSZSNAVTVCMS8A7AJ0WK2';
  const pass = 'PE1.01M4JQSZSNAVTVCMS8A7AJ0WJ9.29845123.9f2cabc0de';
  const checkOutPass = 'PE2.01M4JQSZSNAVTVCMS8A7AJ0WJ9.29845123.7a1bcd2e3f';
  const parkedPath = '/gate/facilities/$facilityId/parked';
  const arrivingPath = '/gate/facilities/$facilityId/arriving';

  Map<String, dynamic> body(RequestOptions request) => request.data is String
      ? jsonDecode(request.data as String) as Map<String, dynamic>
      : Map<String, dynamic>.from(request.data as Map);

  List<RequestOptions> writes(Harness h) =>
      h.http.requests.where((r) => r.method != 'GET').toList();

  /// A booking as the gate sees it: with its plate and the first name.
  Map<String, dynamic> gateBooking({
    String status = 'confirmed',
    String plate = 'KA 01 AB 1234',
    String? checkedInAt,
    String? amountDue,
    String? bookingPaymentStatus,
    String? overstayTotal,
  }) => {
    ...bookingJson(
      status: status,
      checkedInAt: checkedInAt,
      bookingPaymentStatus: bookingPaymentStatus,
      overstayTotal: overstayTotal,
    ),
    'vehicle': {'registration_number': plate},
    'customer_first_name': 'Asha',
    'amount_due': amountDue,
  };

  Harness attendant({
    List<Map<String, String>> facilities = const [
      {'id': facilityId, 'name': 'MG Road Metro Parking'},
    ],
    FakePlateReader? plates,
  }) {
    final h = Harness(token: validToken())..plates = plates;
    h.http.stubs['/gate/facilities'] = {'data': facilities};
    h.http.stubs[parkedPath] = pageJson(const []);
    h.http.stubs[arrivingPath] = pageJson(const []);
    h.http.stubs['/owner/parking-lots/$facilityId/occupancy'] = occupancyJson(
      capacity: 20,
      parkedApp: 4,
    );
    return h;
  }

  Future<void> start(
    WidgetTester tester,
    Harness h, {
    List<String> roles = const ['customer'],
  }) async {
    await tester.binding.setSurfaceSize(const Size(800, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    h.http.respond(200, {'data': userJson(roles: roles)});
    await tester.pumpWidget(
      ProviderScope(overrides: h.overrides, child: const App()),
    );
    await tester.pumpAndSettle();
  }

  group('routing', () {
    testWidgets('an attendant opens on the gate, with no customer tabs', (
      tester,
    ) async {
      final h = attendant();
      await start(tester, h);

      expect(find.text('Ready for the next car'), findsOneWidget);
      for (final tab in ['Gate', 'Inside', 'Arriving', 'Profile']) {
        expect(find.text(tab), findsWidgets);
      }
      for (final tab in ['Explore', 'Bookings', 'Activity']) {
        expect(find.text(tab), findsNothing);
      }
    });

    testWidgets('a customer opens on Explore', (tester) async {
      final h = Harness(token: validToken());
      await start(tester, h);

      expect(find.text('Explore'), findsWidgets);
      expect(find.text('Ready for the next car'), findsNothing);
    });

    testWidgets('an owner who is also an attendant keeps the owner area', (
      tester,
    ) async {
      final h = attendant();
      h.http.stubs['/owner/bookings'] = pageJson(const []);
      await start(tester, h, roles: ['customer', 'owner']);

      expect(find.text('Facilities'), findsWidgets);
      expect(find.text('Ready for the next car'), findsNothing);
    });

    testWidgets('the customer app and back to gate mode, remembered', (
      tester,
    ) async {
      final h = attendant();
      await start(tester, h);

      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use the customer app'));
      await tester.pumpAndSettle();

      expect(find.text('Explore'), findsWidgets);
      expect(h.gatePreferences.prefersCustomerApp[userId], isTrue);

      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Back to gate mode'));
      await tester.pumpAndSettle();

      expect(find.text('Ready for the next car'), findsOneWidget);
      expect(h.gatePreferences.prefersCustomerApp[userId], isFalse);
    });

    testWidgets('an owner switches to gate mode and back, remembered', (
      tester,
    ) async {
      final h = attendant();
      h.http.stubs['/owner/bookings'] = pageJson(const []);
      await start(tester, h, roles: ['customer', 'owner']);

      await tester.tap(find.text('Profile').last);
      await tester.pumpAndSettle();
      // One Gate page: work it yourself, or manage guards.
      await tester.tap(find.text('Gate'));
      await tester.pumpAndSettle();
      expect(find.text('Guards'), findsOneWidget);
      await tester.tap(find.text('Work the gate yourself'));
      await tester.pumpAndSettle();

      expect(find.text('Ready for the next car'), findsOneWidget);
      expect(find.text('Facilities'), findsNothing);
      expect(h.gatePreferences.ownerGateMode[userId], isTrue);

      await tester.tap(find.text('Profile').last);
      await tester.pumpAndSettle();
      expect(find.text('Use the customer app'), findsNothing);
      await tester.tap(find.text('Back to the owner app'));
      await tester.pumpAndSettle();

      expect(find.text('Facilities'), findsWidgets);
      expect(find.text('Ready for the next car'), findsNothing);
      expect(h.gatePreferences.ownerGateMode[userId], isFalse);
    });

    testWidgets('an owner who chose gate mode opens there', (tester) async {
      final h = attendant();
      h.gatePreferences.ownerGateMode[userId] = true;
      await start(tester, h, roles: ['customer', 'owner']);

      expect(find.text('Ready for the next car'), findsOneWidget);
    });

    testWidgets('an attendant who chose the customer app opens there', (
      tester,
    ) async {
      final h = attendant();
      h.gatePreferences.prefersCustomerApp[userId] = true;
      await start(tester, h);

      expect(find.text('Explore'), findsWidgets);
      expect(find.text('Ready for the next car'), findsNothing);
    });
  });

  group('gate', () {
    testWidgets('scan, see the booking, check in, then ready again', (
      tester,
    ) async {
      final h = attendant();
      await start(tester, h);

      h.scanner.next = pass;
      h.http
        ..respond(200, {'data': gateBooking()})
        ..respond(200, {
          'data': bookingJson(
            status: 'parked',
            spaceLabel: 'B1-07',
            checkedInAt: '2026-11-02T04:35:00Z',
          ),
        });
      await tester.tap(find.text('Scan QR code'));
      await tester.pumpAndSettle();

      expect(writes(h).single.path, '/gate/check-in/verify');
      expect(body(writes(h).single), {'code': pass});
      expect(find.text('KA 01 AB 1234'), findsOneWidget);
      expect(find.text('Customer: Asha'), findsOneWidget);
      expect(find.text('Arriving'), findsWidgets);
      // Nothing changed yet.
      expect(writes(h), hasLength(1));

      await tester.tap(find.widgetWithText(PrimaryButton, 'Check in'));
      await tester.pumpAndSettle();

      expect(writes(h).last.path, '/gate/check-in');
      expect(body(writes(h).last), {'code': pass});
      expect(find.text('Checked in'), findsOneWidget);
      expect(find.text('Bay B1-07'), findsOneWidget);

      // Ready for the next car on its own.
      await tester.pump(AppMotion.gateReady);
      await tester.pumpAndSettle();
      expect(find.text('Ready for the next car'), findsOneWidget);
    });

    testWidgets('a check-out pass shows what to collect and checks out', (
      tester,
    ) async {
      final h = attendant();
      await start(tester, h);

      h.scanner.next = checkOutPass;
      h.http
        ..respond(200, {
          'data': gateBooking(
            status: 'parked',
            checkedInAt: '2026-11-02T04:35:00Z',
            overstayTotal: '20.00',
          ),
        })
        ..respond(200, {'data': bookingJson(status: 'completed')});
      await tester.tap(find.text('Scan QR code'));
      await tester.pumpAndSettle();

      expect(writes(h).single.path, '/gate/check-out/verify');
      expect(find.text('Parked'), findsOneWidget);
      expect(find.textContaining('Extra time, 40 min'), findsOneWidget);

      await tester.tap(find.widgetWithText(PrimaryButton, 'Check out'));
      await tester.pumpAndSettle();
      expect(find.text('Confirm check-out'), findsWidgets);
    });

    testWidgets('a plate not due to check in is found parked instead', (
      tester,
    ) async {
      final plates = FakePlateReader()..next = ['KA01AB1234'];
      final h = attendant(plates: plates);
      await start(tester, h);

      h.http
        ..respond(404, apiError('VEHICLE_BOOKING_NOT_FOUND'))
        ..respond(200, {
          'data': gateBooking(
            status: 'parked',
            checkedInAt: '2026-11-02T04:35:00Z',
          ),
        })
        ..respond(200, {'data': bookingJson(status: 'completed')});
      await tester.tap(find.text('Scan number plate'));
      await tester.pumpAndSettle();

      expect(writes(h).map((r) => r.path), [
        '/gate/check-in/verify',
        '/gate/check-out/verify',
      ]);
      expect(body(writes(h).last), {'vehicle_number': 'KA01AB1234'});

      await tester.tap(find.widgetWithText(PrimaryButton, 'Check out'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(PrimaryButton, 'Confirm check-out'));
      await tester.pumpAndSettle();

      expect(writes(h).last.path, '/gate/check-out');
      expect(find.text('Checked out'), findsOneWidget);

      // Or at once, with Next car.
      await tester.tap(find.text('Next car'));
      await tester.pumpAndSettle();
      expect(find.text('Ready for the next car'), findsOneWidget);
    });

    testWidgets('a typed code with another plate is refused, in words', (
      tester,
    ) async {
      final h = attendant();
      await start(tester, h);

      await tester.tap(find.text('Enter code or number'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, '7kq3-mz8d');
      await tester.enterText(find.byType(TextField).last, 'KA01AB9999');
      h.http.respond(422, apiError('VEHICLE_PLATE_MISMATCH'));
      await tester.tap(find.text('Find booking'));
      await tester.pumpAndSettle();

      expect(body(writes(h).single), {
        'code': '7KQ3MZ8D',
        'vehicle_number': 'KA01AB9999',
      });
      expect(find.text('Not done'), findsOneWidget);
      expect(
        find.text(
          "The plate doesn't match the booking's vehicle. Check the vehicle and the number.",
        ),
        findsOneWidget,
      );
      // Ready to scan again straight away.
      expect(find.text('Scan QR code'), findsOneWidget);
    });

    testWidgets('too early is explained after Check in', (tester) async {
      final h = attendant();
      await start(tester, h);

      h.scanner.next = pass;
      h.http
        ..respond(200, {'data': gateBooking()})
        ..respond(409, apiError('CHECK_IN_NOT_ALLOWED'));
      await tester.tap(find.text('Scan QR code'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(PrimaryButton, 'Check in'));
      await tester.pumpAndSettle();

      expect(find.text('Not done'), findsOneWidget);
    });
  });

  testWidgets('Inside lists parked cars, searches by plate and checks out', (
    tester,
  ) async {
    final h = attendant();
    h.http.stubs[parkedPath] = pageJson([
      gateBooking(
        plate: 'KA 05 MN 4321',
        status: 'parked',
        checkedInAt: '2026-11-02T03:00:00Z',
        amountDue: '80.00',
        bookingPaymentStatus: 'paid_online',
      ),
      walkInJson(plate: 'MH12CD5678'),
    ]);
    await start(tester, h);
    await tester.tap(find.text('Inside'));
    await tester.pumpAndSettle();

    expect(find.text('Occupancy now'), findsOneWidget);
    expect(find.text('KA 05 MN 4321'), findsOneWidget);
    expect(find.text('MH12CD5678'), findsOneWidget);
    expect(find.text('Parked for 1 h 0 min'), findsOneWidget);
    expect(find.textContaining('To collect ₹80'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'mh 12');
    await tester.pumpAndSettle();
    final search = h.http.requests.lastWhere((r) => r.path == parkedPath);
    expect(search.queryParameters['search'], 'MH12');

    h.http
      ..respond(200, {
        'data': gateBooking(
          plate: 'KA 05 MN 4321',
          status: 'parked',
          checkedInAt: '2026-11-02T03:00:00Z',
          bookingPaymentStatus: 'paid_online',
        ),
      })
      ..respond(200, {'data': bookingJson(status: 'completed')});
    await tester.tap(find.widgetWithText(SecondaryButton, 'Check out').first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(PrimaryButton, 'Confirm check-out'));
    await tester.pumpAndSettle();

    expect(writes(h).map((r) => r.path), [
      '/gate/check-out/verify',
      '/gate/check-out',
    ]);
    expect(body(writes(h).first), {
      'vehicle_number': 'KA05MN4321',
      'booking_id': bookingId,
    });
    expect(find.text('KA 05 MN 4321 checked out.'), findsOneWidget);
  });

  testWidgets('Arriving checks a booking in by its plate', (tester) async {
    final h = attendant();
    h.http.stubs[arrivingPath] = pageJson([gateBooking()]);
    await start(tester, h);
    await tester.tap(find.text('Arriving').last);
    await tester.pumpAndSettle();

    expect(find.text('KA 01 AB 1234'), findsOneWidget);
    expect(find.text('Customer: Asha'), findsOneWidget);

    await tester.tap(find.widgetWithText(SecondaryButton, 'Check in'));
    await tester.pumpAndSettle();
    expect(find.text('Check in KA 01 AB 1234?'), findsOneWidget);

    h.http.respond(200, {
      'data': bookingJson(
        status: 'parked',
        checkedInAt: '2026-11-02T04:35:00Z',
      ),
    });
    await tester.tap(find.text('Plate matches, check in'));
    await tester.pumpAndSettle();

    expect(writes(h).single.path, '/gate/check-in');
    expect(body(writes(h).single), {
      'vehicle_number': 'KA01AB1234',
      'booking_id': bookingId,
    });
    expect(find.text('KA 01 AB 1234 checked in.'), findsOneWidget);
  });

  testWidgets('the facility switcher changes the lists and is remembered', (
    tester,
  ) async {
    final h = attendant(
      facilities: const [
        {'id': facilityId, 'name': 'MG Road Metro Parking'},
        {'id': secondLot, 'name': 'Indiranagar Parking'},
      ],
    );
    h.http.stubs['/gate/facilities/$secondLot/arriving'] = pageJson(const []);
    await start(tester, h);
    await tester.tap(find.text('Arriving').last);
    await tester.pumpAndSettle();
    expect(h.http.requests.any((r) => r.path == arrivingPath), isTrue);

    await tester.tap(find.byType(ActionChip));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Indiranagar Parking'));
    await tester.pumpAndSettle();

    expect(
      h.http.requests.any(
        (r) => r.path == '/gate/facilities/$secondLot/arriving',
      ),
      isTrue,
    );
    expect(h.gatePreferences.facilityIds[userId], secondLot);
    expect(
      find.descendant(
        of: find.byType(ActionChip),
        matching: find.text('Indiranagar Parking'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('back on another tab goes to the gate; twice there exits', (
    tester,
  ) async {
    final h = attendant();
    await start(tester, h);
    await tester.tap(find.text('Inside'));
    await tester.pumpAndSettle();

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Ready for the next car'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.text('Press back again to exit'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(h.exits, 1);
  });

  testWidgets(
    'a guard signs in with Guard ID and PIN and signs out to end duty',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 1600));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final h = Harness();
      h.http.stubs['/gate/facilities'] = {
        'data': [
          {'id': facilityId, 'name': 'MG Road Metro Parking'},
        ],
      };
      h.http.stubs[parkedPath] = pageJson(const []);
      h.http.stubs[arrivingPath] = pageJson(const []);
      await tester.pumpWidget(
        ProviderScope(overrides: h.overrides, child: const App()),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Gate guard? Sign in with Guard ID'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'g-0001');

      h.http.respond(200, sessionJson());
      h.http.stubs['/gate/me'] = {
        'data': {
          'id': 'g1',
          'guard_id': 'G-0001',
          'name': 'Ramesh',
          'on_duty_since': '2026-11-02T03:30:00Z',
          'duty_ends_by': '2026-11-02T15:30:00Z',
          'access': {
            'park_walk_ins': false,
            'collect_payment': true,
            'see_parked': true,
            'see_arriving': true,
          },
        },
      };
      await tester.enterText(find.byType(TextField).last, '4821');
      await tester.pumpAndSettle();

      final signIn = h.http.requests.singleWhere(
        (r) => r.path == '/auth/guard/sign-in',
      );
      final sent = signIn.data is String
          ? jsonDecode(signIn.data as String) as Map<String, dynamic>
          : Map<String, dynamic>.from(signIn.data as Map);
      expect(sent['guard_id'], 'g-0001');
      expect(sent['pin'], '4821');

      // Straight to the gate; no walk-ins without that access.
      expect(find.text('Ready for the next car'), findsOneWidget);
      expect(find.text('Car without a booking (walk-in)'), findsNothing);

      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();
      expect(find.text('Guard ID G-0001'), findsOneWidget);
      expect(find.textContaining('On duty since'), findsOneWidget);
      expect(find.text('Use the customer app'), findsNothing);

      h.http.respond(204, '');
      await tester.tap(find.text('Sign out and end duty'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sign out and end duty').last);
      await tester.pumpAndSettle();
      expect(h.http.requests.any((r) => r.path == '/auth/logout'), isTrue);
    },
  );
}
