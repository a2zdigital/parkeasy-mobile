import 'package:app/core/api/api_error_code.dart';
import 'package:app/core/api/api_exception.dart';
import 'package:app/features/vehicles/data/models/vehicle.dart';
import 'package:app/features/vehicles/data/vehicles_repository.dart';
import 'package:app/features/vehicles/state/vehicles_notifier.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// One vehicle, read from the API: for a screen opened with only its id.
final vehicleProvider = FutureProvider.autoDispose.family<Vehicle, String>(
  (ref, id) => ref.watch(vehiclesRepositoryProvider).find(id),
);

/// Where "Is this your vehicle?" is.
enum ConfirmStep {
  /// "Yes, it's mine" or "No".
  ask,

  /// Choose family, driver, company or rented.
  relationship,

  /// Answered; [ConfirmOutcome] says how.
  done,
}

enum ConfirmOutcome {
  /// The RC owner's name matched: the customer is the owner.
  owner,

  /// The customer chose how they use the vehicle.
  relationship,
}

class VehicleConfirmState {
  const VehicleConfirmState({
    this.step = ConfirmStep.ask,
    this.isBusy = false,
    this.failure,
    this.ownerNotMatched = false,
    this.outcome,
    this.vehicle,
  });

  final ConfirmStep step;
  final bool isBusy;
  final ApiException? failure;

  /// The RC check ran and the names did not match; the relationship is
  /// asked next.
  final bool ownerNotMatched;
  final ConfirmOutcome? outcome;

  /// The vehicle as the API last answered.
  final Vehicle? vehicle;
}

final vehicleConfirmProvider = NotifierProvider.autoDispose
    .family<VehicleConfirmNotifier, VehicleConfirmState, String>(
      VehicleConfirmNotifier.new,
    );

/// "Is this your vehicle?": the RC owner-name check, or the relationship
/// the customer chooses. Either way the vehicle books the same.
class VehicleConfirmNotifier
    extends AutoDisposeFamilyNotifier<VehicleConfirmState, String> {
  @override
  VehicleConfirmState build(String arg) => const VehicleConfirmState();

  /// "Yes, it's mine": the API matches the RC owner's name.
  Future<void> checkOwner() async {
    if (state.isBusy) return;
    state = VehicleConfirmState(step: state.step, isBusy: true);
    try {
      final vehicle = await ref
          .read(vehiclesRepositoryProvider)
          .checkOwner(arg);
      ref.invalidate(vehiclesProvider);
      state = vehicle.isConfirmedOwner || !vehicle.relationshipRequired
          ? VehicleConfirmState(
              step: ConfirmStep.done,
              outcome: vehicle.isConfirmedOwner
                  ? ConfirmOutcome.owner
                  : ConfirmOutcome.relationship,
              vehicle: vehicle,
            )
          : VehicleConfirmState(
              step: ConfirmStep.relationship,
              ownerNotMatched: true,
              vehicle: vehicle,
            );
    } on ApiException catch (failure) {
      state = VehicleConfirmState(step: state.step, failure: failure);
    }
  }

  /// "No": choose how the vehicle is used.
  void notMine() =>
      state = const VehicleConfirmState(step: ConfirmStep.relationship);

  /// Back to the question.
  void back() => state = const VehicleConfirmState();

  Future<void> choose(VehicleRelationship relationship) async {
    if (state.isBusy) return;
    final notMatched = state.ownerNotMatched;
    state = VehicleConfirmState(
      step: ConfirmStep.relationship,
      isBusy: true,
      ownerNotMatched: notMatched,
    );
    try {
      final vehicle = await ref
          .read(vehiclesRepositoryProvider)
          .setRelationship(arg, relationship);
      ref.invalidate(vehiclesProvider);
      state = VehicleConfirmState(
        step: ConfirmStep.done,
        outcome: ConfirmOutcome.relationship,
        vehicle: vehicle,
      );
    } on ApiException catch (failure) {
      if (failure.code == ApiErrorCode.vehicleRelationshipFixed) {
        // Already the name-matched owner: nothing left to answer.
        ref.invalidate(vehiclesProvider);
        state = const VehicleConfirmState(
          step: ConfirmStep.done,
          outcome: ConfirmOutcome.owner,
        );
        return;
      }
      state = VehicleConfirmState(
        step: ConfirmStep.relationship,
        ownerNotMatched: notMatched,
        failure: failure,
      );
    }
  }
}

class MisuseReportState {
  const MisuseReportState({this.isSending = false, this.failure, this.sent});

  final bool isSending;
  final ApiException? failure;
  final MisuseReport? sent;
}

final misuseReportProvider = NotifierProvider.autoDispose
    .family<MisuseReportNotifier, MisuseReportState, String>(
      MisuseReportNotifier.new,
    );

/// "Someone else added my vehicle": the other accounts' links are paused
/// while our team reviews the report.
class MisuseReportNotifier
    extends AutoDisposeFamilyNotifier<MisuseReportState, String> {
  @override
  MisuseReportState build(String arg) => const MisuseReportState();

  Future<void> send({String? note}) async {
    if (state.isSending || state.sent != null) return;
    final trimmed = note?.trim();
    state = const MisuseReportState(isSending: true);
    try {
      final report = await ref
          .read(vehiclesRepositoryProvider)
          .reportMisuse(
            arg,
            note: trimmed == null || trimmed.isEmpty ? null : trimmed,
          );
      ref.invalidate(vehiclesProvider);
      state = MisuseReportState(sent: report);
    } on ApiException catch (failure) {
      state = MisuseReportState(failure: failure);
    }
  }
}
