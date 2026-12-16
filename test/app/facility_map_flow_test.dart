import 'package:app/app/app.dart';
import 'package:app/core/location/location_service.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/harness.dart';

/// A facility's address (street, PIN code filling the state and city) and
/// its required pin on the Google map.
void main() {
  const list = '/owner/parking-lots';

  List<RequestOptions> writes(Harness h) =>
      h.http.requests.where((r) => r.method != 'GET').toList();

  Future<void> fill(WidgetTester tester, String label, String value) async {
    final field = find.descendant(
      of: find.bySemanticsLabel(label),
      matching: find.byType(TextField),
    );
    await tester.ensureVisible(field);
    await tester.enterText(field, value);
    await tester.pumpAndSettle();
  }

  Future<Harness> atNewFacility(
    WidgetTester tester, {
    bool mapsAvailable = true,
  }) async {
    final h = Harness(token: validToken())..mapsAvailable = mapsAvailable;
    h.http.stubs['/owner/bookings'] = pageJson(const []);
    h.http.stubs[list] = pageJson(const []);
    h.http.stubs['/owner/parking-lot-options'] = optionsJson();
    h.http.stubs['/places/search'] = {
      'data': [
        {
          'id': 'mg-road',
          'name': 'Bengaluru 560001',
          'address': 'Bengaluru, Karnataka 560001, India',
          'latitude': 12.9756,
          'longitude': 77.605,
        },
      ],
    };
    h.http.respond(200, {
      'data': userJson(roles: ['customer', 'owner']),
    });
    await tester.pumpWidget(
      ProviderScope(overrides: h.overrides, child: const App()),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Facilities'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(SecondaryButton, 'Add facility'));
    await tester.pumpAndSettle();
    await fill(tester, 'Facility name', 'MG Road Metro Parking');
    await fill(tester, 'Street address', '12 MG Road');
    return h;
  }

  Future<void> openMap(WidgetTester tester) async {
    final pin = find.text("Pin your facility's entrance");
    await tester.ensureVisible(pin);
    await tester.pumpAndSettle();
    await tester.tap(pin);
    await tester.pumpAndSettle();
  }

  Finder confirm() => find.widgetWithText(PrimaryButton, 'Confirm location');

  testWidgets('the PIN code fills the state and lists its places', (
    tester,
  ) async {
    final h = await atNewFacility(tester);
    expect(
      find.text('Enter the PIN code to choose the city from a list.'),
      findsOneWidget,
    );

    await fill(tester, 'PIN code', '560001');

    expect(
      h.http.requests.where((r) => r.path == '/places/pincodes/560001'),
      hasLength(1),
    );
    expect(find.text('Karnataka'), findsOneWidget);
    expect(find.text('Bengaluru'), findsOneWidget);

    // The city list has the post offices and "Other".
    await tester.tap(find.text('Bengaluru'));
    await tester.pumpAndSettle();
    expect(find.text('Shivajinagar').last, findsOneWidget);
    await tester.tap(find.text('Other').last);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('City (other)'), findsOneWidget);

    // The state is a list of the API's states.
    await tester.tap(find.text('Karnataka'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kerala').last);
    await tester.pumpAndSettle();
    expect(find.text('Kerala'), findsOneWidget);
  });

  testWidgets('an unknown PIN code lets the owner choose and type', (
    tester,
  ) async {
    final h = await atNewFacility(tester);
    h.http.respondTo('/places/pincodes/999999', 404, {
      'error': {'code': 'PINCODE_NOT_FOUND', 'message': 'No.'},
    });
    await fill(tester, 'PIN code', '999999');

    expect(find.textContaining("We couldn't find this PIN code"), findsOne);
    expect(find.bySemanticsLabel('City'), findsOneWidget);
  });

  testWidgets('a lookup that is down lets the owner carry on', (tester) async {
    final h = await atNewFacility(tester);
    h.http.respondTo('/places/pincodes/600001', 503, {
      'error': {'code': 'PINCODE_LOOKUP_UNAVAILABLE', 'message': 'Down.'},
    });
    await fill(tester, 'PIN code', '600001');

    expect(
      find.textContaining("We couldn't look up the PIN code just now"),
      findsOneWidget,
    );
  });

  testWidgets('without a pin, the PIN code area is used to create it', (
    tester,
  ) async {
    final h = await atNewFacility(tester);
    await fill(tester, 'PIN code', '560001');
    await tester.ensureVisible(find.text('I own it'));
    await tester.tap(find.text('I own it'));
    await tester.pumpAndSettle();

    h.http.respond(201, facilityJson());
    h.http.stubs['$list/$facilityId'] = facilityJson();
    await tester.tap(find.widgetWithText(PrimaryButton, 'Create facility'));
    await tester.pumpAndSettle();

    final created = writes(h).single.data as Map;
    expect(created['latitude'], 12.9756);
    expect(created['longitude'], 77.605);
    // On to the guided set-up (its first step to do opens at once; back
    // returns to it), where the Location step refines the pin.
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Set up your facility'), findsOneWidget);
    expect(find.text('2. Location on the map'), findsOneWidget);
  });

  testWidgets('a facility cannot be saved without any pin', (tester) async {
    final h = await atNewFacility(tester);
    h.http.stubs['/places/search'] = {'data': <Object>[]};
    await fill(tester, 'PIN code', '560001');

    await tester.tap(find.widgetWithText(PrimaryButton, 'Create facility'));
    await tester.pumpAndSettle();

    expect(
      find.text("Set the facility's location before saving."),
      findsOneWidget,
    );
    expect(writes(h), isEmpty);
  });

  testWidgets('the map opens on the PIN code area; the owner moves it', (
    tester,
  ) async {
    final h = await atNewFacility(tester);
    await fill(tester, 'PIN code', '560001');
    await openMap(tester);

    final search = h.http.requests.lastWhere((r) => r.path == '/places/search');
    expect(search.queryParameters['query'], 'Bengaluru 560001');
    expect(h.maps.lastCenter, (latitude: 12.9756, longitude: 77.605));
    // Only the area: the owner must move the map (or use their location).
    expect(tester.widget<PrimaryButton>(confirm()).onPressed, isNull);

    await tester.tap(find.byKey(FakeMapView.surface));
    await tester.pumpAndSettle();
    expect(find.text('Pin at 12.976600, 77.606000'), findsOneWidget);
    await tester.tap(confirm());
    await tester.pumpAndSettle();
    expect(find.text('Pinned at 12.97660, 77.60600'), findsOneWidget);
    await tester.ensureVisible(find.text('I own it'));
    await tester.tap(find.text('I own it'));
    await tester.pumpAndSettle();

    h.http.respond(201, facilityJson());
    h.http.stubs['$list/$facilityId'] = facilityJson();
    await tester.tap(find.widgetWithText(PrimaryButton, 'Create facility'));
    await tester.pumpAndSettle();
    final created = writes(h).single.data as Map;
    expect(created['state'], 'Karnataka');
    expect(created['city'], 'Bengaluru');
    expect(created['postal_code'], '560001');
    expect(created['latitude'], closeTo(12.9766, 0.000001));
    expect(created['longitude'], closeTo(77.606, 0.000001));
  });

  testWidgets('without a Maps key the map is unavailable, not a crash', (
    tester,
  ) async {
    final h = await atNewFacility(tester, mapsAvailable: false);
    await fill(tester, 'PIN code', '560001');
    await openMap(tester);

    expect(find.text('Map unavailable'), findsOneWidget);
    expect(find.byKey(FakeMapView.surface), findsNothing);
    expect(tester.widget<PrimaryButton>(confirm()).onPressed, isNull);

    // The phone's location still pins it.
    await tester.tap(find.text('Use my current location'));
    await tester.pumpAndSettle();
    await tester.tap(confirm());
    await tester.pumpAndSettle();
    expect(find.text('Pinned at 12.93520, 77.62450'), findsOneWidget);
    expect(h.location.asked, 1);
  });

  testWidgets('a refused phone location is explained', (tester) async {
    final h = await atNewFacility(tester);
    await fill(tester, 'PIN code', '560001');
    await openMap(tester);
    h.location.failure = LocationFailure.denied;

    await tester.tap(find.text('Use my current location'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Location permission was not given'),
      findsOneWidget,
    );
  });
}
