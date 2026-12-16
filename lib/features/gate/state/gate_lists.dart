import 'package:app/core/api/pagination.dart';
import 'package:app/core/state/cursor_list.dart';
import 'package:app/features/booking/data/models/booking.dart';
import 'package:app/features/gate/data/gate_repository.dart';
import 'package:app/features/gate/state/gate_mode.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// What is typed in the Inside tab's plate search.
final insideSearchProvider = StateProvider.autoDispose<String>((ref) => '');

/// The vehicles parked now at the current facility, app bookings and
/// walk-ins together. Invalidate it after a check-in or check-out.
final insideListProvider =
    NotifierProvider.autoDispose<InsideListNotifier, CursorListState<Booking>>(
      InsideListNotifier.new,
    );

class InsideListNotifier extends CursorListNotifier<Booking> {
  @override
  void watchInputs() {
    ref
      ..watch(currentGateFacilityProvider.select((f) => f?.id))
      ..watch(insideSearchProvider);
  }

  @override
  Future<CursorPage<Booking>> fetchPage(String? cursor) async {
    final lot = ref.read(currentGateFacilityProvider);
    if (lot == null) {
      return const CursorPage(items: [], nextCursor: null, hasMore: false);
    }
    return ref
        .read(gateRepositoryProvider)
        .parked(lot.id, search: ref.read(insideSearchProvider), cursor: cursor);
  }
}

/// Confirmed bookings arriving at the current facility in the next two
/// hours. Invalidate it after a check-in.
final arrivingListProvider =
    NotifierProvider.autoDispose<
      ArrivingListNotifier,
      CursorListState<Booking>
    >(ArrivingListNotifier.new);

class ArrivingListNotifier extends CursorListNotifier<Booking> {
  @override
  void watchInputs() {
    ref.watch(currentGateFacilityProvider.select((f) => f?.id));
  }

  @override
  Future<CursorPage<Booking>> fetchPage(String? cursor) async {
    final lot = ref.read(currentGateFacilityProvider);
    if (lot == null) {
      return const CursorPage(items: [], nextCursor: null, hasMore: false);
    }
    return ref.read(gateRepositoryProvider).arriving(lot.id, cursor: cursor);
  }
}
