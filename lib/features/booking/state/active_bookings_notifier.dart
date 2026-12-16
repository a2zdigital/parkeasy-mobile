import 'package:app/core/api/api_exception.dart';
import 'package:app/core/providers.dart';
import 'package:app/features/booking/data/booking_repository.dart';
import 'package:app/features/booking/data/models/booking.dart';
import 'package:app/features/booking/data/models/booking_status.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// How soon a confirmed booking must start to show on Explore.
const Duration activeBookingLookAhead = Duration(hours: 24);

/// The bookings that need the customer now, most urgent first, from the
/// status and times the API returned. A pure function of its inputs.
///
///  1. Awaiting payment while the hold is still live: the space is lost
///     at the deadline. Earliest deadline first.
///  2. Parked (or confirmed and already checked in): time is running.
///     Earliest end first.
///  3. Confirmed, starting within [activeBookingLookAhead] and not over.
///     Earliest start first.
///
/// Everything else (requests, past, far-off bookings) is left out.
List<Booking> activeBookings(Iterable<Booking> bookings, DateTime now) {
  int rank(Booking booking) => switch (booking.status) {
    BookingStatus.awaitingPayment => 0,
    _ when booking.isCheckedIn => 1,
    _ => 2,
  };
  DateTime key(Booking booking) => switch (rank(booking)) {
    0 => booking.paymentDeadlineAt!,
    1 => booking.endAt,
    _ => booking.startAt,
  };
  bool isActive(Booking booking) => switch (booking.status) {
    BookingStatus.awaitingPayment =>
      booking.paymentDeadlineAt?.isAfter(now) ?? false,
    BookingStatus.parked => true,
    BookingStatus.confirmed when booking.isCheckedIn => true,
    BookingStatus.confirmed =>
      booking.endAt.isAfter(now) &&
          booking.startAt.isBefore(now.add(activeBookingLookAhead)),
    _ => false,
  };

  final byId = <String, Booking>{
    for (final booking in bookings.where(isActive)) booking.id: booking,
  };
  return byId.values.toList()..sort((a, b) {
    final byRank = rank(a).compareTo(rank(b));
    return byRank != 0 ? byRank : key(a).compareTo(key(b));
  });
}

final activeBookingsProvider =
    NotifierProvider.autoDispose<ActiveBookingsNotifier, List<Booking>>(
      ActiveBookingsNotifier.new,
    );

/// The customer's active bookings for the card on Explore. Empty until
/// read, and kept as it was when a refresh fails (a blip of the network
/// never hides a booking or shows an error over the map).
class ActiveBookingsNotifier extends AutoDisposeNotifier<List<Booking>> {
  static const _statuses = [
    BookingStatus.awaitingPayment,
    BookingStatus.confirmed,
    BookingStatus.parked,
  ];

  bool _loading = false;
  bool _disposed = false;

  @override
  List<Booking> build() {
    _disposed = false;
    ref.onDispose(() => _disposed = true);
    Future.microtask(() {
      if (!_disposed) refresh();
    });
    return const [];
  }

  /// Reads the bookings again. A refresh while one is running is dropped,
  /// so resume and the timer never send the same requests twice.
  Future<void> refresh() async {
    if (_loading) return;
    _loading = true;
    try {
      final repository = ref.read(bookingRepositoryProvider);
      final found = <Booking>[];
      for (final status in _statuses) {
        found.addAll(await repository.activeIn(status));
        if (_disposed) return;
      }
      state = activeBookings(found, ref.read(clockProvider)());
    } on ApiException {
      // Kept as it was; the next refresh tries again.
    } finally {
      _loading = false;
    }
  }
}
