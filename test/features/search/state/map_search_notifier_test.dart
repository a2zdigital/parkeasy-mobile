import 'package:app/features/auth/state/session_controller.dart';
import 'package:app/features/search/state/explore_notifier.dart';
import 'package:app/features/search/state/map_search_notifier.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fakes.dart';
import '../../../support/harness.dart';

void main() {
  late Harness h;
  late ProviderContainer container;

  // About 2 km across, in Bengaluru.
  const box = (north: 12.98, south: 12.96, east: 77.61, west: 77.59);

  MapSearchState state() => container.read(mapSearchProvider);
  MapSearchNotifier notifier() => container.read(mapSearchProvider.notifier);
  List<RequestOptions> mapRequests() =>
      h.http.requests.where((r) => r.path == '/parking-lots/map').toList();

  Future<void> settle() async {
    await Future<void>.delayed(const Duration(milliseconds: 30));
    await h.http.idle();
  }

  setUp(() {
    h = Harness();
    h.http.stubs['/parking-lots/map'] = mapJson([markerJson()]);
    container = ProviderContainer(
      overrides: [
        ...h.overrides,
        mapSearchDebounceProvider.overrideWithValue(
          const Duration(milliseconds: 20),
        ),
      ],
    );
    addTearDown(container.dispose);
    container.listen(mapSearchProvider, (_, _) {});
  });

  test('waits for the map to stay still, then searches once', () async {
    notifier()
      ..cameraIdle((north: 13.0, south: 12.9, east: 77.7, west: 77.6))
      ..cameraIdle((north: 12.99, south: 12.95, east: 77.62, west: 77.58))
      ..cameraIdle(box);
    expect(mapRequests(), isEmpty);
    await settle();

    expect(mapRequests(), hasLength(1));
    expect(mapRequests().single.uri.queryParameters['north'], '12.98');
    expect(state().markers.single.name, 'MG Road Metro Parking');
    expect(state().isLoading, isFalse);
  });

  test('a small nudge keeps the pins; a real move searches again', () async {
    notifier().cameraIdle(box);
    await settle();
    notifier().cameraIdle((
      north: box.north + 0.001,
      south: box.south + 0.001,
      east: box.east,
      west: box.west,
    ));
    await settle();
    expect(mapRequests(), hasLength(1));

    notifier().cameraIdle((
      north: box.north + 0.02,
      south: box.south + 0.02,
      east: box.east,
      west: box.west,
    ));
    await settle();
    expect(mapRequests(), hasLength(2));

    // Zooming in is a change too.
    notifier().cameraIdle((
      north: box.north + 0.015,
      south: box.south + 0.025,
      east: box.east - 0.005,
      west: box.west + 0.005,
    ));
    await settle();
    expect(mapRequests(), hasLength(3));
  });

  test('zoomed out too far asks to zoom in, without a request', () async {
    notifier().cameraIdle((north: 13.5, south: 12.5, east: 78.0, west: 77.0));
    await settle();

    expect(state().tooWide, isTrue);
    expect(mapRequests(), isEmpty);
    expect(MapSearchNotifier.diagonalKm(box), inInclusiveRange(2.5, 3.5));
  });

  test('the API refusing the box (422) also asks to zoom in', () async {
    h.http.stubs.remove('/parking-lots/map');
    h.http.respond(422, apiError('VALIDATION_FAILED'));
    notifier().cameraIdle(box);
    await settle();

    expect(state().tooWide, isTrue);
    expect(state().failure, isNull);
  });

  test('a failure keeps the area and "Try again" searches it now', () async {
    h.http.stubs.remove('/parking-lots/map');
    h.http.fail(DioExceptionType.connectionError);
    notifier().cameraIdle(box);
    await settle();
    expect(state().failure, isNotNull);

    h.http.respond(200, mapJson([markerJson()], truncated: true));
    await notifier().retry();

    expect(state().failure, isNull);
    expect(state().truncated, isTrue);
    expect(state().markers, hasLength(1));
  });

  test('an empty area is empty, not an error', () async {
    h.http.stubs['/parking-lots/map'] = mapJson(const []);
    notifier().cameraIdle(box);
    await settle();

    expect(state().isEmpty, isTrue);
  });

  test('uses the default vehicle, and a time window, when set', () async {
    h = Harness(token: validToken());
    h.http.stubs['/parking-lots/map'] = mapJson(const []);
    h.http.stubs['/vehicles'] = {
      'data': [vehicleJson(vehicleType: 'two_wheeler')],
    };
    h.http.respond(200, {'data': userJson()});
    container = ProviderContainer(overrides: h.overrides);
    addTearDown(container.dispose);
    container
      ..listen(mapSearchProvider, (_, _) {})
      ..listen(exploreProvider, (_, _) {})
      ..listen(defaultVehicleTypeProvider, (_, _) {});
    await container.read(sessionControllerProvider.notifier).restore();
    await h.http.idle();
    await h.http.idle();
    expect(container.read(defaultVehicleTypeProvider).value, 'two_wheeler');

    container.read(mapSearchProvider.notifier).cameraIdle(box);
    await settle();
    expect(
      mapRequests().last.uri.queryParameters['filter[vehicle_type]'],
      'two_wheeler',
    );

    // A window chosen on Explore searches the same area again with it.
    await container
        .read(exploreProvider.notifier)
        .selectWindow(
          SearchWindow(
            startAt: DateTime.utc(2026, 11, 2, 10),
            endAt: DateTime.utc(2026, 11, 2, 12),
          ),
        );
    await settle();
    expect(
      mapRequests().last.uri.queryParameters['start_at'],
      '2026-11-02T10:00:00.000Z',
    );
  });

  test('tapping a pin selects it; a new area without it closes it', () async {
    notifier().cameraIdle(box);
    await settle();
    notifier().select('01M4JQSZSNAVTVCMS8A7AJ0WJ9');
    expect(state().selected?.name, 'MG Road Metro Parking');

    h.http.stubs['/parking-lots/map'] = mapJson([markerJson(id: 'other')]);
    notifier().cameraIdle((
      north: 13.1,
      south: 13.08,
      east: 77.61,
      west: 77.59,
    ));
    await settle();
    expect(state().selected, isNull);
  });
}
