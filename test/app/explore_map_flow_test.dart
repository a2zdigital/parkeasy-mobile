import 'package:app/app/app.dart';
import 'package:app/core/location/location_service.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/harness.dart';

/// Explore opens on the map: centred on the phone, priced pins coloured
/// by free spaces, a card for a tapped pin, and every state of the search.
void main() {
  const lotPath = '/parking-lots/01M4JQSZSNAVTVCMS8A7AJ0WJ9';
  const box = (north: 12.95, south: 12.92, east: 77.64, west: 77.61);

  Future<Harness> open(
    WidgetTester tester, {
    void Function(Harness h)? before,
  }) async {
    final h = Harness(
      token: validToken(),
      now: DateTime.utc(2026, 11, 2, 4, 17),
    )..exploreOnMap = true;
    h.http.stubs['/parking-lots/map'] = mapJson([
      markerJson(spacesLeft: 12),
      markerJson(
        id: 'full',
        name: 'Brigade Road Parking',
        availability: 'full',
        rate: '30.00',
        rating: null,
        ratingCount: 0,
      ),
    ]);
    h.http.stubs[lotPath] = lotJson();
    before?.call(h);
    h.http.respond(200, {'data': userJson()});
    await tester.pumpWidget(
      ProviderScope(overrides: h.overrides, child: const App()),
    );
    await tester.pumpAndSettle();
    return h;
  }

  Future<void> stop(WidgetTester tester, Harness h, [Object? at]) async {
    h.markerMap.idle(box);
    await tester.pumpAndSettle();
  }

  int mapSearches(Harness h) =>
      h.http.requests.where((r) => r.path == '/parking-lots/map').length;

  testWidgets('opens on the phone\'s position with priced pins and a legend', (
    tester,
  ) async {
    final h = await open(tester);

    expect(h.location.asked, 1);
    expect(h.markerMap.lastCenter, (latitude: 12.9352, longitude: 77.6245));
    expect(find.text('Map'), findsOneWidget);
    expect(find.text('List'), findsOneWidget);
    // The legend names every colour.
    expect(find.text('Free spaces'), findsOneWidget);
    expect(find.text('Few left'), findsOneWidget);
    expect(find.text('Full'), findsOneWidget);
    expect(find.text('No live count'), findsOneWidget);

    await stop(tester, h);
    final query = h.http.requests
        .lastWhere((r) => r.path == '/parking-lots/map')
        .uri
        .queryParameters;
    expect(query['north'], '12.95');
    expect(query['west'], '77.61');
    expect(find.text('₹40'), findsOneWidget);
    // Full is said in words, not only in colour.
    expect(find.text('₹30 · Full'), findsOneWidget);
    expect(
      find.bySemanticsLabel('MG Road Metro Parking, ₹40, Free spaces'),
      findsOneWidget,
    );
  });

  testWidgets('a tapped pin opens its card, and View opens the facility', (
    tester,
  ) async {
    final h = await open(tester);
    await stop(tester, h);

    await tester.tap(
      find.byKey(FakeMarkerMapView.pinKey(markerJson()['id'] as String)),
    );
    await tester.pumpAndSettle();
    expect(find.text('MG Road Metro Parking'), findsOneWidget);
    expect(find.text('From ₹40 / hour'), findsOneWidget);
    expect(find.text('12 spaces free'), findsOneWidget);
    expect(find.text('4.3 · 12 ratings'), findsOneWidget);

    // Closed, then another pin: its own card, without ratings.
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.text('4.3 · 12 ratings'), findsNothing);
    await tester.tap(find.byKey(FakeMarkerMapView.pinKey('full')));
    await tester.pumpAndSettle();
    expect(find.text('Brigade Road Parking'), findsOneWidget);
    expect(find.text('No ratings yet'), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(FakeMarkerMapView.pinKey(markerJson()['id'] as String)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(PrimaryButton, 'View'));
    await tester.pumpAndSettle();
    expect(h.http.requests.any((r) => r.path == lotPath), isTrue);
  });

  testWidgets('location refused: the default place, explained', (tester) async {
    final h = await open(
      tester,
      before: (h) => h.location.failure = LocationFailure.denied,
    );

    expect(h.markerMap.lastCenter, (latitude: 12.9716, longitude: 77.5946));
    expect(find.textContaining('location'), findsWidgets);
    await stop(tester, h);
    expect(find.text('₹40'), findsOneWidget);
  });

  group('location explanation before the phone\'s prompt', () {
    const defaultPlace = (latitude: 12.9716, longitude: 77.5946);
    const title = 'Find parking near you';

    testWidgets('shown when undecided; Allow asks and centres on the phone', (
      tester,
    ) async {
      final h = await open(
        tester,
        before: (h) => h.location.permission = LocationAccess.undecided,
      );

      expect(find.text(title), findsOneWidget);
      expect(
        find.text(
          "Your location is used only to show parking nearby. It isn't shared.",
        ),
        findsOneWidget,
      );
      expect(h.location.asked, 0);

      await tester.tap(find.widgetWithText(PrimaryButton, 'Allow location'));
      await tester.pumpAndSettle();
      expect(find.text(title), findsNothing);
      expect(h.location.asked, 1);
      expect(h.markerMap.lastCenter, (latitude: 12.9352, longitude: 77.6245));
    });

    testWidgets('Not now opens on the default place without asking, and '
        '"Use my location" on the map asks later', (tester) async {
      final h = await open(
        tester,
        before: (h) => h.location.permission = LocationAccess.undecided,
      );

      await tester.tap(find.widgetWithText(SecondaryButton, 'Not now'));
      await tester.pumpAndSettle();
      expect(find.text(title), findsNothing);
      expect(h.location.asked, 0);
      expect(h.markerMap.lastCenter, defaultPlace);
      // Not a refusal: no warning banner.
      expect(find.textContaining('Allow location to find'), findsNothing);

      // Back to the list and to the map: not shown again this session.
      await tester.tap(find.text('List'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Map'));
      await tester.pumpAndSettle();
      expect(find.text(title), findsNothing);
      expect(h.location.asked, 0);

      await tester.tap(find.byTooltip('Use my location').last);
      await tester.pumpAndSettle();
      expect(h.location.asked, 1);
    });

    testWidgets('not shown when already allowed', (tester) async {
      final h = await open(tester);
      expect(find.text(title), findsNothing);
      expect(h.location.asked, 1);
    });

    testWidgets('not shown when turned off for good: the settings banner', (
      tester,
    ) async {
      final h = await open(
        tester,
        before: (h) => h
          ..location.permission = LocationAccess.deniedForever
          ..location.failure = LocationFailure.deniedForever,
      );
      expect(find.text(title), findsNothing);
      expect(h.markerMap.lastCenter, defaultPlace);
      expect(find.text('Open settings'), findsOneWidget);
    });
  });

  testWidgets('zoomed out, nothing here, more than shown, and failures', (
    tester,
  ) async {
    final h = await open(tester);

    h.markerMap.idle((north: 13.5, south: 12.5, east: 78.0, west: 77.0));
    await tester.pumpAndSettle();
    expect(find.text('Zoom in to see parking.'), findsOneWidget);

    h.http.stubs['/parking-lots/map'] = mapJson(const []);
    await stop(tester, h);
    expect(
      find.text(
        'No parking in this area. Move the map to look nearby, or switch to the list.',
      ),
      findsOneWidget,
    );

    h.http.stubs['/parking-lots/map'] = mapJson([
      markerJson(),
    ], truncated: true);
    h.markerMap.idle((north: 12.99, south: 12.96, east: 77.64, west: 77.61));
    await tester.pumpAndSettle();
    expect(
      find.text('Showing 1 places. Zoom in to see all of them.'),
      findsOneWidget,
    );

    h.http.stubs.remove('/parking-lots/map');
    h.http.fail(DioExceptionType.connectionError);
    h.markerMap.idle((north: 13.2, south: 13.17, east: 77.64, west: 77.61));
    await tester.pumpAndSettle();
    final before = mapSearches(h);
    expect(find.widgetWithText(TextAction, 'Try again'), findsOneWidget);

    h.http.respond(200, mapJson([markerJson()]));
    await tester.tap(find.widgetWithText(TextAction, 'Try again'));
    await tester.pumpAndSettle();
    expect(mapSearches(h), before + 1);
    expect(find.text('₹40'), findsOneWidget);
  });

  testWidgets('the List keeps the results list, and the choice is kept', (
    tester,
  ) async {
    await open(
      tester,
      before: (h) =>
          h.http.stubs['/parking-lots'] = searchJson([summaryJson()]),
    );

    await tester.tap(find.text('List'));
    await tester.pumpAndSettle();
    expect(find.text('From ₹40 / hour'), findsOneWidget);
    expect(find.text('Free spaces'), findsNothing);
  });

  testWidgets('without a Maps key Explore is the list only', (tester) async {
    final h = await open(
      tester,
      before: (h) {
        h.mapsAvailable = false;
        h.http.stubs['/parking-lots'] = searchJson([summaryJson()]);
      },
    );

    expect(find.text('Map'), findsNothing);
    expect(find.text('From ₹40 / hour'), findsOneWidget);
    expect(h.location.asked, 0);
  });
}
