import 'package:app/core/maps/location_picker.dart';
import 'package:app/features/booking/data/models/booking.dart';
import 'package:app/features/parking_lot/data/models/facility_gate.dart';
import 'package:app/features/parking_lot/data/models/gate_type.dart';
import 'package:app/features/parking_lot/data/models/parking_lot.dart';

/// Where to send the customer at [lot]: the first gate (lowest sort order)
/// that lets vehicles in, or out when [leaving], or the facility's own pin
/// when it has no such gate. A pure function of its inputs.
({MapPoint point, FacilityGate? gate}) facilityDestination(
  ParkingLot lot, {
  bool leaving = false,
}) {
  final wanted = leaving ? GateType.exit : GateType.entry;
  final gates =
      lot.gates
          .where((gate) => gate.type == wanted || gate.type == GateType.both)
          .toList()
        ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
  if (gates.isEmpty) {
    return (
      point: (latitude: lot.latitude, longitude: lot.longitude),
      gate: null,
    );
  }
  final gate = gates.first;
  return (
    point: (latitude: gate.latitude, longitude: gate.longitude),
    gate: gate,
  );
}

/// Whether the booking is for a two-wheeler, which travels faster in town
/// and has its own navigation mode.
bool isTwoWheeler(String vehicleType) => vehicleType == 'two_wheeler';

/// Whether [booking] is inside the facility, so the way out matters.
bool isLeaving(Booking booking) => booking.isCheckedIn;
