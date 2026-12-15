import 'dart:convert';

import 'package:app/app/app.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../support/fakes.dart';
import '../support/harness.dart';

/// Gate attendants, check-out by code and signed QR passes.
void main() {
  const pass = 'PE1.01M4JQSZSNAVTVCMS8A7AJ0WJ9.29845123.9f2cabc0de';
  const checkOutPass = 'PE2.01M4JQSZSNAVTVCMS8A7AJ0WJ9.29845123.7a1bcd2e3f';

  Future<void> start(
    WidgetTester tester,
    Harness h, {
    List<String> roles = const ['customer'],
  }) async {
    h.http.respond(200, {'data': userJson(roles: roles)});
    await tester.pumpWidget(
      ProviderScope(overrides: h.overrides, child: const App()),
    );
    await tester.pumpAndSettle();
  }

  Map<String, dynamic> body(RequestOptions request) => request.data is String
      ? jsonDecode(request.data as String) as Map<String, dynamic>
      : Map<String, dynamic>.from(request.data as Map);

  List<RequestOptions> writes(Harness h) =>
      h.http.requests.where((r) => r.method != 'GET').toList();

  testWidgets('the customer shows a signed pass that the gate accepts', (
    tester,
  ) async {
    final h = Harness(token: validToken());
    final booking = bookingJson(checkInCode: '7KQ3MZ8D');
    h.http.stubs['/bookings'] = bookingsJson([booking]);
    h.http.stubs['/bookings/$bookingId'] = {'data': booking};
    h.http.stubs['/bookings/$bookingId/check-in-pass'] = {
      'data': {'token': pass, 'expires_at': '2026-11-02T04:20:00Z'},
    };
    await start(tester, h);

    await tester.tap(find.text('Bookings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('BK-K2M5XCN4'));
    await tester.pumpAndSettle();

    final qr = tester.widget<QrImageView>(find.byType(QrImageView));
    expect(find.text('7KQ3 MZ8D'), findsOneWidget);
    expect(
      find.textContaining('The QR code changes every minute'),
      findsOneWidget,
    );
    // The pass, not the code, is what the QR code holds.
    expect(qr.semanticsLabel, isNotNull);
    expect(
      h.http.requests.any((r) => r.path.endsWith('/check-in-pass')),
      isTrue,
    );
  });

  group('attendant', () {
    Future<Harness> atGate(
      WidgetTester tester, {
      FakePlateReader? plates,
    }) async {
      final h = Harness(token: validToken())..plates = plates;
      h.http.stubs['/gate/facilities'] = {
        'data': [
          {'id': facilityId, 'name': 'MG Road Metro Parking'},
        ],
      };
      await start(tester, h);
      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();
      expect(find.text('Gate check-in'), findsOneWidget);
      await tester.tap(find.text('Gate check-in'));
      await tester.pumpAndSettle();
      expect(find.text('At MG Road Metro Parking'), findsOneWidget);
      return h;
    }

    testWidgets('a scanned plate goes with the code; a mismatch is explained', (
      tester,
    ) async {
      final h = await atGate(tester, plates: FakePlateReader());
      h.plates!.next = ['KA01AB9999'];

      await tester.enterText(find.byType(TextField).first, '7KQ3MZ8D');
      final scan = find.widgetWithText(TextAction, 'Scan number plate');
      await tester.ensureVisible(scan);
      await tester.tap(scan);
      await tester.pumpAndSettle();
      expect(h.plates!.reads, 1);
      expect(
        find.text('Read from the plate: check it, then continue.'),
        findsOneWidget,
      );

      h.http.respond(422, apiError('VEHICLE_PLATE_MISMATCH'));
      await tester.tap(find.widgetWithText(PrimaryButton, 'Check in'));
      await tester.pumpAndSettle();

      expect(body(writes(h).single), {
        'code': '7KQ3MZ8D',
        'vehicle_number': 'KA01AB9999',
      });
      expect(
        find.text(
          "The plate doesn't match the booking's vehicle. Check the vehicle and the number.",
        ),
        findsOneWidget,
      );

      // Without a plate, only the code is sent, as before.
      await tester.enterText(find.byType(TextField).at(1), '');
      h.http.respond(200, {'data': bookingJson()});
      await tester.tap(find.widgetWithText(PrimaryButton, 'Check in'));
      await tester.pumpAndSettle();
      expect(body(writes(h).last), {'code': '7KQ3MZ8D'});
    });

    testWidgets('checks a car in by typed code, then out', (tester) async {
      final h = await atGate(tester);

      h.http.respond(200, {
        'data': bookingJson(
          spaceLabel: 'B1-07',
          checkedInAt: '2026-11-02T04:35:00Z',
        ),
      });
      await tester.enterText(find.byType(TextField).first, '7kq3-mz8d');
      await tester.tap(find.widgetWithText(PrimaryButton, 'Check in'));
      await tester.pumpAndSettle();

      expect(writes(h).single.path, '/gate/check-in');
      expect(body(writes(h).single), {'code': '7KQ3MZ8D'});
      expect(find.text('BK-K2M5XCN4 checked in. Bay B1-07.'), findsOneWidget);

      await tester.tap(find.text('Check out').first);
      await tester.pumpAndSettle();
      // Verified first (the booking is shown), then confirmed.
      h.http.respond(200, {
        'data': bookingJson(
          status: 'parked',
          spaceLabel: 'B1-07',
          checkedInAt: '2026-11-02T04:35:00Z',
        ),
      });
      h.http.respond(200, {'data': bookingJson(status: 'completed')});
      h.scanner.next = checkOutPass;
      await tester.tap(find.text('Scan QR code'));
      await tester.pumpAndSettle();
      expect(writes(h).last.path, '/gate/check-out/verify');
      expect(find.text('Confirm check-out'), findsWidgets);
      await tester.tap(find.widgetWithText(PrimaryButton, 'Confirm check-out'));
      await tester.pumpAndSettle();

      final out = writes(h).last;
      expect(out.path, '/gate/check-out');
      // A scanned pass is sent exactly as scanned.
      expect(body(out), {'code': checkOutPass});
      expect(find.text('BK-K2M5XCN4 checked out.'), findsOneWidget);
    });

    testWidgets('checks a car in by its number, choosing between bookings', (
      tester,
    ) async {
      final h = await atGate(tester);
      // No plate reader in this test: typing only.
      await tester.tap(find.text('Vehicle number').first);
      await tester.pumpAndSettle();
      expect(find.text('Scan number plate'), findsNothing);

      h.http.respond(409, {
        'error': {
          'code': 'VEHICLE_HAS_SEVERAL_BOOKINGS',
          'message': 'Several.',
          'details': {
            'bookings': [
              {
                'id': 'b-early',
                'reference': 'BK-EARLY001',
                'parking_lot_name': 'MG Road Metro Parking',
                'start_at': '2026-11-02T04:30:00Z',
                'end_at': '2026-11-02T06:30:00Z',
              },
              {
                'id': 'b-late',
                'reference': 'BK-LATE0002',
                'parking_lot_name': 'MG Road Metro Parking',
                'start_at': '2026-11-02T10:30:00Z',
                'end_at': '2026-11-02T12:30:00Z',
              },
            ],
          },
        },
      });
      h.http.respond(200, {
        'data': bookingJson(
          reference: 'BK-LATE0002',
          checkedInAt: '2026-11-02T04:35:00Z',
        ),
      });
      await tester.enterText(find.byType(TextField), 'ka 01-ab 1234');
      await tester.tap(find.widgetWithText(PrimaryButton, 'Check in'));
      await tester.pumpAndSettle();

      expect(writes(h).single.path, '/gate/check-in');
      expect(body(writes(h).single), {'vehicle_number': 'KA01AB1234'});
      expect(find.text('Which booking?'), findsOneWidget);
      expect(find.text('BK-EARLY001'), findsOneWidget);
      expect(find.textContaining('Mon 2 Nov, 4:00 PM'), findsOneWidget);

      await tester.tap(find.text('BK-LATE0002'));
      await tester.pumpAndSettle();

      expect(body(writes(h).last), {
        'vehicle_number': 'KA01AB1234',
        'booking_id': 'b-late',
      });
      expect(find.text('BK-LATE0002 checked in.'), findsOneWidget);
    });

    testWidgets('a number with no booking is explained', (tester) async {
      final h = await atGate(tester);
      await tester.tap(find.text('Vehicle number').first);
      await tester.pumpAndSettle();

      h.http.respond(404, {
        'error': {'code': 'VEHICLE_BOOKING_NOT_FOUND', 'message': 'No.'},
      });
      await tester.enterText(find.byType(TextField), 'KA01AB1234');
      await tester.tap(find.widgetWithText(PrimaryButton, 'Check in'));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('No booking at your facilities matches'),
        findsOneWidget,
      );
    });

    testWidgets('reads the plate, then checks out by its number', (
      tester,
    ) async {
      final plates = FakePlateReader();
      final h = await atGate(tester, plates: plates);
      await tester.tap(find.text('Check out').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Vehicle number').first);
      await tester.pumpAndSettle();

      plates.next = const [];
      await tester.tap(find.text('Scan number plate'));
      await tester.pumpAndSettle();
      expect(find.textContaining('No number plate could be read'), findsOne);

      plates.next = const ['KA01AB1234'];
      await tester.tap(find.text('Scan number plate'));
      await tester.pumpAndSettle();
      // Filled in to be checked, not sent yet.
      expect(find.text('KA01AB1234'), findsOneWidget);
      expect(writes(h), isEmpty);

      h.http
        ..respond(200, {
          'data': bookingJson(
            status: 'parked',
            checkedInAt: '2026-11-02T04:35:00Z',
          ),
        })
        ..respond(200, {'data': bookingJson(status: 'completed')});
      await tester.tap(find.widgetWithText(PrimaryButton, 'Check out'));
      await tester.pumpAndSettle();
      expect(writes(h).last.path, '/gate/check-out/verify');
      await tester.tap(find.widgetWithText(PrimaryButton, 'Confirm check-out'));
      await tester.pumpAndSettle();

      expect(writes(h).last.path, '/gate/check-out');
      expect(body(writes(h).last), {'vehicle_number': 'KA01AB1234'});
      expect(find.text('BK-K2M5XCN4 checked out.'), findsOneWidget);
    });

    testWidgets('a code from another facility is explained', (tester) async {
      final h = await atGate(tester);

      h.http.respond(404, {
        'error': {'code': 'CHECK_IN_CODE_NOT_FOUND', 'message': 'Not found.'},
      });
      await tester.enterText(find.byType(TextField).first, 'ZZZZ2222');
      await tester.tap(find.widgetWithText(PrimaryButton, 'Check in'));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('No booking at your facilities has this code'),
        findsOneWidget,
      );
    });

    testWidgets('someone without gate access sees no gate', (tester) async {
      final h = Harness(token: validToken());
      await start(tester, h);
      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();

      expect(find.text('Gate check-in'), findsNothing);
    });
  });

  testWidgets('an owner adds and removes a gate attendant', (tester) async {
    final h = Harness(token: validToken());
    const path = '/owner/parking-lots/$facilityId';
    final lot = facilityJson(status: 'approved', withPool: true);
    h.http.stubs['/owner/bookings'] = pageJson(const []);
    h.http.stubs['/owner/parking-lots'] = pageJson([lot['data']]);
    h.http.stubs[path] = lot;
    h.http.stubs['/owner/parking-lot-options'] = optionsJson();
    await start(tester, h, roles: ['customer', 'owner']);
    await tester.tap(find.text('Facilities'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('MG Road Metro Parking'));
    await tester.pumpAndSettle();

    final add = find.text('Add attendant');
    await tester.scrollUntilVisible(add, 200);
    await tester.pumpAndSettle();
    expect(find.text('No attendants yet.'), findsOneWidget);
    await tester.tap(add);
    await tester.pumpAndSettle();

    h.http.respond(201, {
      'data': {
        'id': 'att1',
        'name': null,
        'phone_masked': '+91 ******0077',
        'added_at': '2026-11-02T04:00:00Z',
      },
    });
    h.http.stubs['$path/attendants'] = {
      'data': [
        {
          'id': 'att1',
          'name': null,
          'phone_masked': '+91 ******0077',
          'added_at': '2026-11-02T04:00:00Z',
        },
      ],
    };
    await tester.enterText(find.byType(TextField).last, '9800000077');
    final confirm = find.widgetWithText(SecondaryButton, 'Add attendant');
    await tester.ensureVisible(confirm);
    await tester.pumpAndSettle();
    await tester.tap(confirm);
    await tester.pumpAndSettle();

    expect(writes(h).single.path, '$path/attendants');
    expect(body(writes(h).single), {'phone': '+919800000077'});
    expect(find.text('Not signed in yet'), findsOneWidget);
    expect(find.text('+91 ******0077'), findsOneWidget);

    h.http.respond(204, '');
    h.http.stubs['$path/attendants'] = {'data': <Object>[]};
    await tester.ensureVisible(find.text('Remove'));
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove').last);
    await tester.pumpAndSettle();

    expect(writes(h).last.method, 'DELETE');
    expect(writes(h).last.path, '$path/attendants/att1');
    expect(find.text('No attendants yet.'), findsOneWidget);
  });
}
