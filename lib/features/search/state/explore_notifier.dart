import 'package:app/core/api/api_exception.dart';
import 'package:app/core/config/app_config.dart';
import 'package:app/core/providers.dart';
import 'package:app/features/parking_lot/data/models/code_name.dart';
import 'package:app/features/parking_lot/data/models/parking_lot_summary.dart';
import 'package:app/features/search/data/search_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final exploreProvider = NotifierProvider<ExploreNotifier, ExploreState>(
  ExploreNotifier.new,
);

class ExploreState {
  const ExploreState({
    required this.origin,
    this.items = const [],
    this.isLoading = false,
    this.failure,
    this.page = 0,
    this.hasMore = false,
    this.isLoadingMore = false,
    this.loadMoreFailure,
    this.vehicleType,
    this.vehicleTypes = const [],
    this.window,
    this.radiusKm,
  });

  final SearchOrigin origin;

  /// A wider search area chosen after an empty result; null is the app's
  /// default radius.
  final double? radiusKm;
  final List<ParkingLotSummary> items;

  /// The first page is loading and there is nothing to show yet.
  final bool isLoading;

  /// The first page could not be loaded.
  final ApiException? failure;

  final int page;
  final bool hasMore;
  final bool isLoadingMore;

  /// A later page could not be loaded; what is already shown stays.
  final ApiException? loadMoreFailure;

  /// The selected vehicle-type code, or null for all.
  final String? vehicleType;

  /// The vehicle types seen in unfiltered results, offered as filters.
  final List<CodeName> vehicleTypes;

  /// Arrival and departure: when set, only facilities with a free space
  /// for the whole window are shown, with how many are free.
  final SearchWindow? window;

  bool get isEmpty => !isLoading && failure == null && items.isEmpty;
}

/// An arrival and departure to search free spaces for.
class SearchWindow {
  const SearchWindow({required this.startAt, required this.endAt});

  final DateTime startAt;
  final DateTime endAt;

  @override
  bool operator ==(Object other) =>
      other is SearchWindow && other.startAt == startAt && other.endAt == endAt;

  @override
  int get hashCode => Object.hash(startAt, endAt);
}

class ExploreNotifier extends Notifier<ExploreState> {
  // Each new search invalidates the answers of the ones before it, so a
  // slow response can never overwrite a newer one.
  int _generation = 0;
  bool _disposed = false;

  @override
  ExploreState build() {
    _disposed = false;
    ref.onDispose(() => _disposed = true);
    final origin = ref.read(appConfigProvider).searchOrigin;
    Future.microtask(() {
      if (!_disposed) load();
    });
    return ExploreState(isLoading: true, origin: origin);
  }

  /// Loads the first page for the current filter. Also the pull-to-refresh
  /// and "Try again" action; while refreshing, the shown list stays.
  Future<void> load() async {
    final generation = ++_generation;
    final hadItems = state.items.isNotEmpty;
    state = ExploreState(
      origin: state.origin,
      radiusKm: state.radiusKm,
      items: state.items,
      isLoading: !hadItems,
      page: state.page,
      hasMore: state.hasMore,
      vehicleType: state.vehicleType,
      window: state.window,
      vehicleTypes: state.vehicleTypes,
    );

    try {
      final result = await _fetch(1);
      if (_disposed || generation != _generation) return;

      state = ExploreState(
        origin: state.origin,
        radiusKm: state.radiusKm,
        items: result.items,
        page: result.page,
        hasMore: result.hasMore,
        vehicleType: state.vehicleType,
        window: state.window,
        vehicleTypes: state.vehicleType == null
            ? _vehicleTypesIn(result.items)
            : state.vehicleTypes,
      );
    } on ApiException catch (failure) {
      if (_disposed || generation != _generation) return;

      state = ExploreState(
        origin: state.origin,
        radiusKm: state.radiusKm,
        // A failed refresh keeps the list; a failed first load shows the error.
        items: state.items,
        failure: hadItems ? null : failure,
        loadMoreFailure: hadItems ? failure : null,
        page: state.page,
        hasMore: state.hasMore,
        vehicleType: state.vehicleType,
        window: state.window,
        vehicleTypes: state.vehicleTypes,
      );
    }
  }

  Future<void> loadMore() async {
    if (state.isLoading || state.isLoadingMore || !state.hasMore) return;

    final generation = _generation;
    state = ExploreState(
      origin: state.origin,
      radiusKm: state.radiusKm,
      items: state.items,
      page: state.page,
      hasMore: state.hasMore,
      isLoadingMore: true,
      vehicleType: state.vehicleType,
      window: state.window,
      vehicleTypes: state.vehicleTypes,
    );

    try {
      final result = await _fetch(state.page + 1);
      if (_disposed || generation != _generation) return;

      state = ExploreState(
        origin: state.origin,
        radiusKm: state.radiusKm,
        items: [...state.items, ...result.items],
        page: result.page,
        hasMore: result.hasMore,
        vehicleType: state.vehicleType,
        window: state.window,
        vehicleTypes: state.vehicleTypes,
      );
    } on ApiException catch (failure) {
      if (_disposed || generation != _generation) return;

      state = ExploreState(
        origin: state.origin,
        radiusKm: state.radiusKm,
        items: state.items,
        page: state.page,
        hasMore: state.hasMore,
        loadMoreFailure: failure,
        vehicleType: state.vehicleType,
        window: state.window,
        vehicleTypes: state.vehicleTypes,
      );
    }
  }

  /// Filters by a vehicle-type code; null shows all.
  Future<void> selectVehicleType(String? code) async {
    if (code == state.vehicleType) return;

    state = ExploreState(
      origin: state.origin,
      radiusKm: state.radiusKm,
      isLoading: true,
      vehicleType: code,
      window: state.window,
      vehicleTypes: state.vehicleTypes,
    );
    await load();
  }

  /// Searches free spaces for [window]; null searches without times.
  /// The API validates the window like a booking.
  Future<void> selectWindow(SearchWindow? window) async {
    if (window == state.window) return;

    state = ExploreState(
      origin: state.origin,
      radiusKm: state.radiusKm,
      isLoading: true,
      vehicleType: state.vehicleType,
      vehicleTypes: state.vehicleTypes,
      window: window,
    );
    await load();
  }

  Future<void> selectOrigin(SearchOrigin origin) async {
    if (origin.latitude == state.origin.latitude &&
        origin.longitude == state.origin.longitude) {
      return;
    }

    state = ExploreState(
      origin: origin,
      isLoading: true,
      vehicleType: state.vehicleType,
      window: state.window,
      vehicleTypes: state.vehicleTypes,
    );
    await load();
  }

  /// The largest area the API searches.
  static const double maxRadiusKm = 50;

  /// The radius the next "wider area" search would use, or null when the
  /// search already covers the largest area.
  double? get widerRadiusKm {
    final current =
        state.radiusKm ?? ref.read(appConfigProvider).searchRadiusKm;
    if (current >= maxRadiusKm) return null;
    final next = current * 2;
    return next > maxRadiusKm ? maxRadiusKm : next;
  }

  /// After an empty result: search the same place over a larger area.
  Future<void> widenArea() async {
    final radius = widerRadiusKm;
    if (radius == null) return;
    state = ExploreState(
      origin: state.origin,
      radiusKm: radius,
      isLoading: true,
      vehicleType: state.vehicleType,
      window: state.window,
      vehicleTypes: state.vehicleTypes,
    );
    await load();
  }

  Future<void> useDefaultOrigin() async {
    await selectOrigin(ref.read(appConfigProvider).searchOrigin);
  }

  Future<({List<ParkingLotSummary> items, int page, bool hasMore})> _fetch(
    int page,
  ) async {
    final origin = state.origin;
    final config = ref.read(appConfigProvider);
    final result = await ref
        .read(searchRepositoryProvider)
        .near(
          latitude: origin.latitude,
          longitude: origin.longitude,
          radiusKm: state.radiusKm ?? config.searchRadiusKm,
          vehicleType: state.vehicleType,
          startAt: state.window?.startAt,
          endAt: state.window?.endAt,
          page: page,
        );
    return (items: result.items, page: result.page, hasMore: result.hasMore);
  }

  static List<CodeName> _vehicleTypesIn(List<ParkingLotSummary> items) {
    final byCode = <String, CodeName>{};
    for (final item in items) {
      for (final pool in item.pools) {
        byCode.putIfAbsent(pool.vehicleType.code, () => pool.vehicleType);
      }
    }
    return byCode.values.toList();
  }
}
