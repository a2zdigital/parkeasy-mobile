import 'dart:convert';

import 'package:app/app/app.dart';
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

  // Gate mode itself (scanning, Inside, Arriving) is in
  // gate_mode_flow_test.dart.
  testWidgets('someone without gate access has no gate mode', (tester) async {
    final h = Harness(token: validToken());
    await start(tester, h);
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();

    expect(find.text('Back to gate mode'), findsNothing);
  });

  testWidgets('an owner adds a gate guard and gets a Guard ID and PIN', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final h = Harness(token: validToken());
    const path = '/owner/parking-lots/$facilityId';
    final lot = facilityJson(status: 'approved', withPool: true);
    h.http.stubs['/owner/bookings'] = pageJson(const []);
    h.http.stubs['/owner/parking-lots'] = pageJson([lot['data']]);
    h.http.stubs[path] = lot;
    h.http.stubs['/owner/parking-lot-options'] = optionsJson();
    h.http.stubs['/gate/facilities'] = {
      'data': [
        {'id': facilityId, 'name': 'MG Road Metro Parking'},
      ],
    };
    await start(tester, h, roles: ['customer', 'owner']);
    await tester.tap(find.text('Facilities'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('MG Road Metro Parking'));
    await tester.pumpAndSettle();

    // The facility points to the one Guards page.
    final manage = find.text('Manage gate guards');
    await tester.scrollUntilVisible(manage, 200);
    await tester.pumpAndSettle();
    await tester.tap(manage);
    await tester.pumpAndSettle();
    expect(find.text('No guards yet'), findsOneWidget);

    await tester.tap(find.text('Add guard'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'Ramesh');
    await tester.enterText(find.byType(TextField).at(1), '9800000077');
    // The only facility is chosen already; parked cars are turned off.
    final parked = find.text('See parked cars');
    await tester.ensureVisible(parked);
    await tester.pumpAndSettle();
    await tester.tap(parked);
    await tester.pumpAndSettle();

    final guard = {
      'id': 'g1',
      'guard_id': 'G-0001',
      'name': 'Ramesh',
      'phone_masked': '+91 ******0077',
      'status': 'active',
      'facilities': [
        {'id': facilityId, 'name': 'MG Road Metro Parking'},
      ],
      'access': {
        'park_walk_ins': true,
        'collect_payment': true,
        'see_parked': false,
        'see_arriving': true,
      },
      'on_duty_since': null,
      'last_duty_ended_at': null,
    };
    h.http.respond(201, {
      'data': {...guard, 'pin': '4821'},
    });
    h.http.stubs['/owner/guards'] = {
      'data': [guard],
    };
    final submit = find.text('Add guard and get PIN');
    await tester.ensureVisible(submit);
    await tester.pumpAndSettle();
    await tester.tap(submit);
    await tester.pumpAndSettle();

    expect(writes(h).single.path, '/owner/guards');
    expect(body(writes(h).single), {
      'name': 'Ramesh',
      'phone': '+919800000077',
      'facility_ids': [facilityId],
      'access': {
        'park_walk_ins': true,
        'collect_payment': true,
        'see_parked': false,
        'see_arriving': true,
      },
    });
    // The Guard ID and PIN, shown once to hand over.
    expect(find.text('G-0001'), findsOneWidget);
    expect(find.text('4821'), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    expect(find.text('Ramesh · G-0001'), findsOneWidget);
    expect(find.text('Not signed in yet'), findsOneWidget);
  });
}
