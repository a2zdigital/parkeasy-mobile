import 'package:app/core/maps/directions.dart';
import 'package:app/core/maps/location_picker.dart';
import 'package:app/features/booking/state/booking_directions.dart';
import 'package:app/features/parking_lot/data/models/parking_lot.dart';
import 'package:app/features/parking_lot/state/parking_lot_provider.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Starts turn-by-turn navigation in a maps app to [lot]'s entry gate (or
/// its exit when [leaving]), and says so when no app could open it.
Future<void> navigateToLot(
  BuildContext context,
  WidgetRef ref,
  ParkingLot lot, {
  required String? vehicleType,
  bool leaving = false,
}) => _navigate(
  context,
  ref,
  facilityDestination(lot, leaving: leaving).point,
  twoWheeler: vehicleType != null && isTwoWheeler(vehicleType),
);

/// As [navigateToLot], reading the facility first by its [lotId]: from a
/// booking, which carries only the facility's ID and name.
Future<void> navigateToLotById(
  BuildContext context,
  WidgetRef ref,
  String lotId, {
  required String? vehicleType,
  bool leaving = false,
}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final failed = context.l10n.directionsUnavailable;
  final ParkingLot lot;
  try {
    lot = await ref.read(parkingLotProvider(lotId).future);
  } on Exception {
    messenger?.showSnackBar(SnackBar(content: Text(failed)));
    return;
  }
  if (!context.mounted) return;
  await navigateToLot(
    context,
    ref,
    lot,
    vehicleType: vehicleType,
    leaving: leaving,
  );
}

Future<void> _navigate(
  BuildContext context,
  WidgetRef ref,
  MapPoint to, {
  required bool twoWheeler,
}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final failed = context.l10n.directionsUnavailable;
  final opened = await ref
      .read(directionsLauncherProvider)
      .navigate(to, twoWheeler: twoWheeler);
  if (!opened) messenger?.showSnackBar(SnackBar(content: Text(failed)));
}
