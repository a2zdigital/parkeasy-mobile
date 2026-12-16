import 'package:app/features/booking/data/models/booking.dart';
import 'package:app/features/gate/data/extra_time_payment.dart';
import 'package:app/features/gate/data/gate_repository.dart';
import 'package:app/features/gate/state/gate_lists.dart';
import 'package:app/features/gate/state/walk_in_notifiers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The gate's work in gate mode: finding the booking for what was scanned
/// or typed, and checking it in or out. After a change the Inside and
/// Arriving lists and the facility's occupancy are read again.
final gateDeskProvider = Provider.autoDispose<GateDesk>(GateDesk.new);

class GateDesk {
  GateDesk(this._ref);

  final Ref _ref;

  GateRepository get _gate => _ref.read(gateRepositoryProvider);

  /// The booking [credential] would check in; changes nothing.
  Future<Booking> findForCheckIn(GateCredential credential) =>
      _gate.verifyCheckIn(credential);

  /// The parked booking [credential] would check out; changes nothing.
  Future<Booking> findForCheckOut(GateCredential credential) =>
      _gate.verifyCheckOut(credential);

  Future<Booking> checkIn(GateCredential credential) async {
    final booking = await _gate.checkIn(credential);
    _refresh(booking.parkingLot.id);
    return booking;
  }

  Future<Booking> checkOut(
    GateCredential credential,
    CheckOutChoice choice,
  ) async {
    final booking = await _gate.checkOut(credential, choice);
    _refresh(booking.parkingLot.id);
    return booking;
  }

  void _refresh(String lotId) {
    _ref
      ..invalidate(insideListProvider)
      ..invalidate(arrivingListProvider)
      ..invalidate(occupancyProvider(lotId));
  }
}
