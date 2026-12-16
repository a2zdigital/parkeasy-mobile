import 'package:app/app/app.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/harness.dart';
import '../support/owner_onboarding.dart';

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

    // The owner-details form, with the reason first.
    expect(
      find.text('What to fix: The PAN name does not match the business.'),
      findsOneWidget,
    );
    await fillOwnerDetails(tester);
    h.http.respond(200, onboardingJson());
    // Sent again, the application is back with the reviewers.
    h.http.stubs['/owner/application'] = ownerJson(status: 'pending');
    await sendOwnerDetails(tester);

    expect(writes(h).single.path, '/owner/onboarding');
    expect(find.text("We're confirming your details"), findsOneWidget);
  });

  testWidgets('a pending application shows where it stands', (tester) async {
    final h = Harness(token: validToken());
    h.tokens.registrationIntent = 'owner';
    h.http.stubs['/owner/application'] = ownerJson(status: 'pending');
    await start(tester, h);

    // The details, to change, and the way to the status.
    expect(find.text('Your details'), findsOneWidget);
    expect(find.textContaining('We have your details'), findsOneWidget);
    await tester.tap(find.text('See where it stands'));
    await tester.pumpAndSettle();

    expect(find.text("We're confirming your details"), findsOneWidget);
    final waiting = tester.widget<PrimaryButton>(
      find.widgetWithText(PrimaryButton, 'Waiting for approval…'),
    );
    expect(waiting.onPressed, isNull);
    expect(find.text('Change my details'), findsOneWidget);
  });

  testWidgets('once approved in the background, Add facility opens by itself', (
    tester,
  ) async {
    final h = Harness(token: validToken());
    h.tokens.registrationIntent = 'owner';
    h.http.stubs['/owner/application'] = ownerJson(status: 'pending');
    h.http.stubs['/owner/bookings'] = pageJson(const []);
    h.http.stubs['/owner/parking-lots'] = pageJson(const []);
    h.http.stubs['/owner/parking-lot-options'] = optionsJson();
    h.http.stubs['/places/states'] = {
      'data': ['Karnataka'],
    };
    await start(tester, h);
    await fillOwnerDetails(tester);
    h.http.respond(200, onboardingJson());
    await sendOwnerDetails(tester);

    // Accepted, being confirmed: the checks so far, and a wait that never
    // lets the owner reach a facility screen that would refuse them.
    expect(find.text("We're confirming your details"), findsOneWidget);
    expect(find.text('Your PAN is confirmed.'), findsOneWidget);
    expect(
      find.text('Your bank account is saved. A person will confirm it.'),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(find.text("We're confirming your details"), findsOneWidget);
    expect(
      h.http.requests.where((r) => r.path.startsWith('/owner/parking-lots')),
      isEmpty,
    );

    h.http.stubs['/owner/application'] = ownerJson();
    h.http.stubs['/me'] = {
      'data': userJson(roles: ['customer', 'owner']),
    };
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();

    expect(find.text("We're confirming your details"), findsNothing);
    expect(find.text('New facility'), findsOneWidget);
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

    expect(find.widgetWithText(PrimaryButton, 'Book'), findsWidgets);
  });
}
