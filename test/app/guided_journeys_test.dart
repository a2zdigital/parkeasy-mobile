import 'package:app/app/app.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/harness.dart';

/// Screens that used to end in a status with no next step now offer one
/// (Product & Engineering Improvement Proposal, guided journeys).
void main() {
  const lotPath = '/parking-lots/01M4JQSZSNAVTVCMS8A7AJ0WJ9';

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

  List<RequestOptions> writes(Harness h) =>
      h.http.requests.where((r) => r.method != 'GET').toList();

  testWidgets('no parking found offers a wider search area', (tester) async {
    final h = Harness(token: validToken());
    h.http.stubs['/parking-lots'] = searchJson(const []);
    await start(tester, h);

    // The app searches 25 km by default; the next step is the API's 50 km.
    await tester.tap(find.text('Search within 50 km'));
    await tester.pumpAndSettle();

    final search = h.http.requests.lastWhere(
      (r) => r.uri.path == '/api/v1/parking-lots',
    );
    expect(search.uri.queryParameters['radius_km'], '50.0');
    expect(find.textContaining('Search within'), findsNothing);
  });

  testWidgets('a rejected application says what to fix and can be sent again', (
    tester,
  ) async {
    final h = Harness(token: validToken());
    h.tokens.registrationIntent = 'owner';
    h.http.stubs['/owner/application'] = ownerJson(
      status: 'rejected',
      reason: 'The PAN name does not match the business.',
    );
    await start(tester, h);

    expect(
      find.text('What to fix: The PAN name does not match the business.'),
      findsOneWidget,
    );
    h.http.respond(201, ownerJson(status: 'pending'));
    await tester.tap(find.text('Apply again'));
    await tester.pumpAndSettle();

    final apply = writes(h).single;
    expect(apply.path, '/owner/application');
    expect(find.text('Application under review'), findsOneWidget);
  });

  testWidgets('a pending application shows what happens next', (tester) async {
    tester.view.physicalSize = const Size(1170, 4000);
    addTearDown(tester.view.resetPhysicalSize);
    final h = Harness(token: validToken());
    h.tokens.registrationIntent = 'owner';
    h.http.stubs['/owner/application'] = ownerJson(status: 'pending');
    await start(tester, h);

    expect(find.text('What happens next'), findsOneWidget);
    expect(find.text('Add your Aadhaar and PAN cards'), findsOneWidget);
    expect(find.text('Application approved'), findsOneWidget);
  });

  testWidgets('once approved automatically, the owner area opens by itself', (
    tester,
  ) async {
    Map<String, dynamic> card(String id, String number) => {
      'id': id,
      'type': 'identity',
      'file_name': '$id.jpg',
      'mime_type': 'image/jpeg',
      'size_bytes': 2048,
      'created_at': '2026-11-02T04:00:00Z',
      'document_number': number,
      'identity_verification': {'status': 'verified'},
    };
    final h = Harness(token: validToken());
    h.tokens.registrationIntent = 'owner';
    h.http.stubs['/owner/application'] = ownerJson(status: 'pending');
    h.http.stubs['/owner/application/documents'] = {
      'data': [card('d1', 'XXXX XXXX 2346'), card('d2', 'ABCPE1234F')],
    };
    h.http.stubs['/owner/bookings'] = pageJson(const []);
    await start(tester, h);
    expect(find.text('Application under review'), findsOneWidget);

    // Still waiting: stays on the application.
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    expect(find.text('Application under review'), findsOneWidget);

    h.http.stubs['/owner/application'] = ownerJson();
    h.http.stubs['/me'] = {
      'data': userJson(roles: ['customer', 'owner']),
    };
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();

    expect(find.text('Application under review'), findsNothing);
    expect(find.text('Earnings'), findsWidgets);
    expect(find.text('Explore'), findsNothing);
  });

  testWidgets('a draft facility shows what it needs to go live', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1170, 6000);
    addTearDown(tester.view.resetPhysicalSize);
    final h = Harness(token: validToken());
    final facility = facilityJson(withPool: true);
    h.http.stubs['/owner/bookings'] = pageJson(const []);
    h.http.stubs['/owner/parking-lots'] = pageJson([facility['data']]);
    h.http.stubs['/owner/parking-lots/01M4JQSZSNAVTVCMS8A7AJ0WJ9'] = facility;
    h.http.stubs['/owner/parking-lot-options'] = optionsJson();
    await start(tester, h, roles: ['customer', 'owner']);

    // No bookings yet: the empty list points to the facilities.
    expect(find.text('Check my facilities'), findsOneWidget);
    await tester.tap(find.text('Check my facilities'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('MG Road Metro Parking'));
    await tester.pumpAndSettle();

    expect(find.text('Get your parking live'), findsOneWidget);
    expect(find.text('Opening hours'), findsWidgets);
    expect(find.textContaining('of 7 done'), findsOneWidget);

    // Another facility's document does not count for this one.
    expect(find.text('No property document yet.'), findsOneWidget);
    Map<String, dynamic> deed(String lotId, String file) => {
      'id': 'doc-$file',
      'type': 'property',
      'file_name': file,
      'mime_type': 'application/pdf',
      'size_bytes': 2048,
      'created_at': '2026-11-02T04:00:00Z',
      'scan_status': 'pending',
      'parking_lot': {'id': lotId, 'name': 'A facility'},
    };
    const lotId = '01M4JQSZSNAVTVCMS8A7AJ0WJ9';
    h.files.next = pickedFile('deed.pdf');
    h.http.respond(201, {'data': deed(lotId, 'deed.pdf')});
    h.http.stubs['/owner/application/documents'] = {
      'data': [deed(lotId, 'deed.pdf'), deed('another-lot', 'other.pdf')],
    };
    await tester.tap(find.text('Add document'));
    await tester.pumpAndSettle();

    final upload = writes(h).single;
    expect(upload.path, '/owner/application/documents');
    expect(Map.fromEntries((upload.data as FormData).fields), {
      'type': 'property',
      'parking_lot_id': lotId,
    });
    expect(find.text('deed.pdf'), findsOneWidget);
    expect(find.text('other.pdf'), findsNothing);
    expect(find.text('No property document yet.'), findsNothing);
  });

  testWidgets('after a visit the same parking can be booked again', (
    tester,
  ) async {
    final h = Harness(token: validToken());
    h.http.stubs['/bookings'] = bookingsJson([
      bookingJson(status: 'completed'),
    ]);
    h.http.stubs['/bookings/$bookingId'] = {
      'data': bookingJson(status: 'completed'),
    };
    h.http.stubs[lotPath] = lotJson();
    await start(tester, h);
    await tester.tap(find.text('Bookings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Past'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('MG Road Metro Parking').first);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Book this parking again'));
    await tester.pumpAndSettle();

    expect(find.text('Choose time'), findsWidgets);
  });
}
