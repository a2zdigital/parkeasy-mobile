import 'dart:async';
import 'dart:math' as math;

import 'package:app/core/api/api_client.dart';
import 'package:app/core/api/api_exception.dart';
import 'package:app/core/maps/marker_map.dart';
import 'package:app/features/auth/state/session_controller.dart';
import 'package:app/features/auth/state/session_state.dart';
import 'package:app/features/search/data/models/parking_lot_marker.dart';
import 'package:app/features/search/data/search_repository.dart';
import 'package:app/features/search/state/explore_notifier.dart';
import 'package:app/features/vehicles/data/vehicles_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final mapSearchProvider =
    NotifierProvider.autoDispose<MapSearchNotifier, MapSearchState>(
      MapSearchNotifier.new,
    );

/// Whether Explore shows the map (true) or the list. It opens on the map
/// and remembers the customer's choice while the app is open.
final exploreOnMapProvider = StateProvider<bool>((ref) => true);

/// The customer chose "Not now" on the location explanation: it is not
/// shown again while the app is open; "Use my location" still asks.
final locationPrimerDeclinedProvider = StateProvider<bool>((ref) => false);

/// How long the map must stay still before its area is searched. A test
/// makes it shorter.
final mapSearchDebounceProvider = Provider<Duration>(
  (ref) => const Duration(milliseconds: 400),
);

/// The vehicle type of the customer's default vehicle, used for the map
/// when no vehicle type is chosen. Null for guests, customers without a
/// vehicle, and when the vehicles cannot be read.
final defaultVehicleTypeProvider = FutureProvider.autoDispose<String?>((
  ref,
) async {
  final signedIn = ref.watch(
    sessionControllerProvider.select((session) => session is SignedIn),
  );
  if (!signedIn) return null;
  try {
    final vehicles = await ref.watch(vehiclesRepositoryProvider).list();
    if (vehicles.isEmpty) return null;
    final chosen =
        vehicles.where((v) => v.isDefault).firstOrNull ?? vehicles.first;
    return chosen.vehicleType;
  } on ApiException {
    return null;
  }
});

class MapSearchState {
  const MapSearchState({
    this.box,
    this.markers = const [],
    this.isLoading = false,
    this.failure,
    this.tooWide = false,
    this.truncated = false,
    this.maxMarkers = 0,
    this.selectedId,
  });

  /// The area last searched; null before the map first stops.
  final MapBox? box;
  final List<ParkingLotMarker> markers;
  final bool isLoading;

  /// The area could not be searched; the pins already shown stay.
  final ApiException? failure;

  /// The map shows more than the API searches: zoom in.
  final bool tooWide;

  /// More facilities are in view than are shown ([maxMarkers]).
  final bool truncated;
  final int maxMarkers;

  /// The pin whose card is open.
  final String? selectedId;

  ParkingLotMarker? get selected =>
      markers.where((m) => m.id == selectedId).firstOrNull;

  /// Searched, nothing found, and nothing in the way of the answer.
  bool get isEmpty =>
      box != null &&
      !isLoading &&
      failure == null &&
      !tooWide &&
      markers.isEmpty;

  MapSearchState copyWith({
    MapBox? box,
    List<ParkingLotMarker>? markers,
    bool? isLoading,
    ApiException? failure,
    bool clearFailure = false,
    bool? tooWide,
    bool? truncated,
    int? maxMarkers,
    String? selectedId,
    bool clearSelection = false,
  }) => MapSearchState(
    box: box ?? this.box,
    markers: markers ?? this.markers,
    isLoading: isLoading ?? this.isLoading,
    failure: clearFailure ? null : failure ?? this.failure,
    tooWide: tooWide ?? this.tooWide,
    truncated: truncated ?? this.truncated,
    maxMarkers: maxMarkers ?? this.maxMarkers,
    selectedId: clearSelection ? null : selectedId ?? this.selectedId,
  );
}

/// The facilities in the map's visible area. Searched when the map stops
/// moving, after a short pause, and only when the area changed enough to
/// matter; a newer search cancels the one before it.
class MapSearchNotifier extends AutoDisposeNotifier<MapSearchState> {
  /// The widest area the API searches, corner to corner.
  static const double maxDiagonalKm = 50;

  /// A move smaller than this share of the area, without zooming, keeps
  /// the pins already shown.
  static const double minShift = 0.2;

  Timer? _debounce;
  RequestCancel? _inFlight;
  MapBox? _pending;

  // Each search invalidates the answers of the ones before it.
  int _generation = 0;

  /// What the last search was for; a change in either searches again.
  String? _searchedFilter;

  @override
  MapSearchState build() {
    ref.onDispose(() {
      _debounce?.cancel();
      _inFlight?.cancel();
    });
    // A new vehicle type or time window searches the same area again.
    ref.listen(
      exploreProvider.select((s) => (s.vehicleType, s.window)),
      (_, _) => _refilter(),
    );
    ref.listen(defaultVehicleTypeProvider, (_, _) => _refilter());
    return const MapSearchState();
  }

  /// The map stopped on [box]: search it after the pause.
  void cameraIdle(MapBox box) {
    _pending = box;
    _debounce?.cancel();
    _debounce = Timer(ref.read(mapSearchDebounceProvider), () {
      final pending = _pending;
      if (pending != null) _search(pending);
    });
  }

  /// "Try again": the last area, now.
  Future<void> retry() async {
    final box = _pending ?? state.box;
    if (box != null) await _search(box, force: true);
  }

  void select(String id) => state = state.copyWith(selectedId: id);

  void clearSelection() => state = state.copyWith(clearSelection: true);

  void _refilter() {
    final box = _pending ?? state.box;
    if (box != null && _filter != _searchedFilter) _search(box, force: true);
  }

  String? get _vehicleType =>
      ref.read(exploreProvider).vehicleType ??
      ref.read(defaultVehicleTypeProvider).valueOrNull;

  String get _filter {
    final window = ref.read(exploreProvider).window;
    return '$_vehicleType|${window?.startAt}|${window?.endAt}';
  }

  Future<void> _search(MapBox box, {bool force = false}) async {
    final filter = _filter;
    if (!force &&
        filter == _searchedFilter &&
        state.failure == null &&
        !_changedEnough(state.box, box)) {
      return;
    }

    final generation = ++_generation;
    _inFlight?.cancel();
    _inFlight = null;

    if (diagonalKm(box) > maxDiagonalKm) {
      // No request: the API would refuse it.
      _searchedFilter = null;
      state = MapSearchState(box: box, tooWide: true);
      return;
    }

    final cancel = _inFlight = RequestCancel();
    state = state.copyWith(box: box, isLoading: true, clearFailure: true);
    final window = ref.read(exploreProvider).window;
    try {
      final result = await ref
          .read(searchRepositoryProvider)
          .inBounds(
            north: box.north,
            south: box.south,
            east: box.east,
            west: box.west,
            vehicleType: _vehicleType,
            startAt: window?.startAt,
            endAt: window?.endAt,
            cancel: cancel,
          );
      if (generation != _generation) return;
      _searchedFilter = filter;
      final selected = state.selectedId;
      state = MapSearchState(
        box: box,
        markers: result.markers,
        truncated: result.truncated,
        maxMarkers: result.maxMarkers,
        // The open card stays while its facility is still in view.
        selectedId: result.markers.any((m) => m.id == selected)
            ? selected
            : null,
      );
    } on ApiException catch (failure) {
      if (generation != _generation) return;
      if (failure.status == 422) {
        _searchedFilter = null;
        state = MapSearchState(box: box, tooWide: true);
        return;
      }
      state = state.copyWith(isLoading: false, failure: failure);
    } finally {
      if (identical(_inFlight, cancel)) _inFlight = null;
    }
  }

  /// Whether [next] differs enough from [last] to search again: zoomed in
  /// or out, or moved by more than [minShift] of the area.
  static bool _changedEnough(MapBox? last, MapBox next) {
    if (last == null) return true;
    final lastHeight = last.north - last.south;
    final lastWidth = _width(last);
    if (lastHeight <= 0 || lastWidth <= 0) return true;
    final heightRatio = (next.north - next.south) / lastHeight;
    final widthRatio = _width(next) / lastWidth;
    if ((heightRatio - 1).abs() > minShift ||
        (widthRatio - 1).abs() > minShift) {
      return true;
    }
    final northShift =
        ((next.north + next.south) / 2 - (last.north + last.south) / 2).abs();
    final eastShift = (_centreLongitude(next) - _centreLongitude(last)).abs();
    return northShift / lastHeight > minShift ||
        eastShift / lastWidth > minShift;
  }

  static double _width(MapBox box) {
    final width = box.east - box.west;
    return width < 0 ? width + 360 : width;
  }

  static double _centreLongitude(MapBox box) => box.west + _width(box) / 2;

  /// The distance between the box's corners, in kilometres.
  static double diagonalKm(MapBox box) {
    const earthKm = 6371.0;
    double radians(double degrees) => degrees * math.pi / 180;
    final dLat = radians(box.north - box.south);
    final dLng = radians(_width(box));
    final a =
        math.pow(math.sin(dLat / 2), 2) +
        math.cos(radians(box.south)) *
            math.cos(radians(box.north)) *
            math.pow(math.sin(dLng / 2), 2);
    return 2 * earthKm * math.asin(math.min(1, math.sqrt(a)));
  }
}
