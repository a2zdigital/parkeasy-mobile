import 'package:app/core/api/api_error_code.dart';
import 'package:app/core/api/api_exception.dart';
import 'package:app/core/api/idempotency_key.dart';
import 'package:app/features/booking/data/models/booking.dart';
import 'package:app/features/gate/data/occupancy.dart';
import 'package:app/features/gate/data/walk_in_receipt.dart';
import 'package:app/features/gate/data/walk_in_repository.dart';
import 'package:app/features/gate/state/gate_lists.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// How full one facility is now. Refreshed by invalidating it: pull to
/// refresh, and after each walk-in in or out.
final occupancyProvider = FutureProvider.autoDispose.family<Occupancy, String>(
  (ref, lotId) => ref.watch(walkInRepositoryProvider).occupancy(lotId),
);

/// The walk-ins parked at one facility now, newest first.
final parkedWalkInsProvider = AsyncNotifierProvider.autoDispose
    .family<ParkedWalkInsNotifier, ParkedWalkIns, String>(
      ParkedWalkInsNotifier.new,
    );

class ParkedWalkIns {
  const ParkedWalkIns({
    required this.items,
    this.nextCursor,
    this.hasMore = false,
    this.isLoadingMore = false,
    this.loadMoreFailure,
  });

  final List<Booking> items;
  final String? nextCursor;
  final bool hasMore;
  final bool isLoadingMore;
  final ApiException? loadMoreFailure;
}

class ParkedWalkInsNotifier
    extends AutoDisposeFamilyAsyncNotifier<ParkedWalkIns, String> {
  @override
  Future<ParkedWalkIns> build(String arg) async {
    final page = await ref.watch(walkInRepositoryProvider).list(arg);
    return ParkedWalkIns(
      items: page.items,
      nextCursor: page.nextCursor,
      hasMore: page.hasMore,
    );
  }

  Future<void> loadMore() async {
    final current = state.valueOrNull;
    if (current == null || !current.hasMore || current.isLoadingMore) return;
    state = AsyncData(
      ParkedWalkIns(
        items: current.items,
        nextCursor: current.nextCursor,
        hasMore: current.hasMore,
        isLoadingMore: true,
      ),
    );
    try {
      final page = await ref
          .read(walkInRepositoryProvider)
          .list(arg, cursor: current.nextCursor);
      state = AsyncData(
        ParkedWalkIns(
          items: [...current.items, ...page.items],
          nextCursor: page.nextCursor,
          hasMore: page.hasMore,
        ),
      );
    } on ApiException catch (failure) {
      state = AsyncData(
        ParkedWalkIns(
          items: current.items,
          nextCursor: current.nextCursor,
          hasMore: current.hasMore,
          loadMoreFailure: failure,
        ),
      );
    }
  }
}

/// Parking a walk-in at one facility.
final parkWalkInProvider = NotifierProvider.autoDispose
    .family<ParkWalkInNotifier, ParkWalkInState, String>(
      ParkWalkInNotifier.new,
    );

class ParkWalkInState {
  const ParkWalkInState({this.isSubmitting = false, this.failure, this.parked});

  final bool isSubmitting;
  final ApiException? failure;

  /// The walk-in just parked; set once, for the sheet to close.
  final Booking? parked;
}

/// Parks a walk-in. The idempotency key is made when the person first
/// presses Park and reused for every retry of that press, so a retry after
/// a lost answer never parks the vehicle twice; it is dropped after
/// success or when what is being sent changes.
class ParkWalkInNotifier
    extends AutoDisposeFamilyNotifier<ParkWalkInState, String> {
  String? _key;
  String? _keyFor;

  @override
  ParkWalkInState build(String arg) => const ParkWalkInState();

  Future<void> park({
    required String vehicleNumber,
    required String vehicleType,
    String? note,
  }) async {
    if (state.isSubmitting || state.parked != null) return;
    final trimmedNote = note?.trim();
    final request = '$vehicleNumber|$vehicleType|${trimmedNote ?? ''}';
    if (_keyFor != request) {
      _key = null;
      _keyFor = request;
    }
    final key = _key ??= newIdempotencyKey();
    state = const ParkWalkInState(isSubmitting: true);
    try {
      final booking = await ref
          .read(walkInRepositoryProvider)
          .park(
            arg,
            vehicleNumber: vehicleNumber,
            vehicleType: vehicleType,
            note: trimmedNote == null || trimmedNote.isEmpty
                ? null
                : trimmedNote,
            idempotencyKey: key,
          );
      _key = null;
      _keyFor = null;
      ref
        ..invalidate(occupancyProvider(arg))
        ..invalidate(parkedWalkInsProvider(arg))
        ..invalidate(insideListProvider);
      state = ParkWalkInState(parked: booking);
    } on ApiException catch (failure) {
      // A refusal is final for this key; only a transient failure keeps it.
      if (!failure.isTransient) _key = null;
      state = ParkWalkInState(failure: failure);
    }
  }
}

/// One walk-in at one facility.
typedef WalkInRef = ({String lotId, String bookingId});

/// Checking a walk-in out.
final walkInCheckOutProvider = NotifierProvider.autoDispose
    .family<WalkInCheckOutNotifier, WalkInCheckOutState, WalkInRef>(
      WalkInCheckOutNotifier.new,
    );

class WalkInCheckOutState {
  const WalkInCheckOutState({
    this.method = WalkInPaymentMethod.cash,
    this.isSubmitting = false,
    this.failure,
    this.receipt,
  });

  final WalkInPaymentMethod method;
  final bool isSubmitting;
  final ApiException? failure;

  /// Set once the walk-in is checked out.
  final WalkInReceipt? receipt;

  /// The walk-in left already, or cannot be checked out: the list is stale.
  bool get isStale =>
      failure?.code == ApiErrorCode.alreadyCheckedOut ||
      failure?.code == ApiErrorCode.invalidBookingState;
}

class WalkInCheckOutNotifier
    extends AutoDisposeFamilyNotifier<WalkInCheckOutState, WalkInRef> {
  String? _key;

  @override
  WalkInCheckOutState build(WalkInRef arg) => const WalkInCheckOutState();

  void choose(WalkInPaymentMethod method) {
    if (state.isSubmitting || state.receipt != null) return;
    if (method != state.method) _key = null;
    state = WalkInCheckOutState(method: method);
  }

  Future<void> checkOut() async {
    if (state.isSubmitting || state.receipt != null) return;
    final method = state.method;
    final key = _key ??= newIdempotencyKey();
    state = WalkInCheckOutState(method: method, isSubmitting: true);
    try {
      final receipt = await ref
          .read(walkInRepositoryProvider)
          .checkOut(arg.bookingId, method: method, idempotencyKey: key);
      _key = null;
      _refreshLists();
      state = WalkInCheckOutState(method: method, receipt: receipt);
    } on ApiException catch (failure) {
      if (!failure.isTransient) _key = null;
      final next = WalkInCheckOutState(method: method, failure: failure);
      if (next.isStale) _refreshLists();
      state = next;
    } on Object {
      // A response the app cannot read: the check-out may have happened.
      _refreshLists();
      state = WalkInCheckOutState(
        method: method,
        failure: const ApiException(code: ApiErrorCode.unknown),
      );
    }
  }

  void _refreshLists() {
    ref
      ..invalidate(occupancyProvider(arg.lotId))
      ..invalidate(parkedWalkInsProvider(arg.lotId))
      ..invalidate(insideListProvider);
  }
}
