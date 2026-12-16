import 'package:app/core/api/api_error_code.dart';
import 'package:app/core/api/api_exception.dart';
import 'package:app/core/api/idempotent_attempt.dart';
import 'package:app/core/providers.dart';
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

  /// The RC owner's name did not match: update the profile name, or say
  /// how the vehicle is used.
  notMatched,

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

/// True when the profile name is missing or a stand-in such as
/// "Customer": the RC owner's name cannot match it, so the customer is
/// asked to update it before the check.
bool isPlaceholderName(String? name) {
  final trimmed = name?.trim().toLowerCase() ?? '';
  return trimmed.isEmpty || _placeholderNames.contains(trimmed);
}

const _placeholderNames = {'customer', 'user', 'owner'};

class VehicleConfirmState {
  const VehicleConfirmState({
    this.step = ConfirmStep.ask,
    this.isBusy = false,
    this.failure,
    this.ownerNotMatched = false,
    this.alreadyChecked = false,
    this.ownerCheck,
    this.outcome,
    this.vehicle,
  });

  final ConfirmStep step;
  final bool isBusy;
  final ApiException? failure;

  /// The RC check ran and the names did not match.
  final bool ownerNotMatched;

  /// The API answered `VEHICLE_OWNER_ALREADY_CHECKED`: an earlier check
  /// did not match, and it is not run again.
  final bool alreadyChecked;

  /// What the check compared, when the API said.
  final OwnerCheck? ownerCheck;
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
  /// The RC check is billed: one key per attempt, reused on a retry.
  late final IdempotentAttempt _attempt = IdempotentAttempt(
    newKey: ref.read(idempotencyKeyFactoryProvider),
    wait: ref.read(retryDelayProvider),
  );

  @override
  VehicleConfirmState build(String arg) => const VehicleConfirmState();

  /// "Yes, it's mine": the API matches the RC owner's name.
  Future<void> checkOwner() async {
    if (state.isBusy) return;
    state = const VehicleConfirmState(isBusy: true);
    try {
      final repository = ref.read(vehiclesRepositoryProvider);
      final vehicle = await _attempt.run(
        (key) => repository.checkOwner(arg, idempotencyKey: key),
      );
      ref.invalidate(vehiclesProvider);
      if (vehicle.isConfirmedOwner || !vehicle.relationshipRequired) {
        state = VehicleConfirmState(
          step: ConfirmStep.done,
          outcome: vehicle.isConfirmedOwner
              ? ConfirmOutcome.owner
              : ConfirmOutcome.relationship,
          ownerCheck: vehicle.ownerCheck,
          vehicle: vehicle,
        );
      } else {
        state = VehicleConfirmState(
          step: ConfirmStep.notMatched,
          ownerNotMatched: true,
          ownerCheck: vehicle.ownerCheck,
          vehicle: vehicle,
        );
      }
    } on ApiException catch (failure) {
      if (failure.code == ApiErrorCode.vehicleOwnerAlreadyChecked) {
        state = const VehicleConfirmState(
          step: ConfirmStep.notMatched,
          ownerNotMatched: true,
          alreadyChecked: true,
        );
        return;
      }
      state = VehicleConfirmState(failure: failure);
    }
  }

  /// "No", or "Tell us how you use it": choose how the vehicle is used.
  void notMine() => state = VehicleConfirmState(
    step: ConfirmStep.relationship,
    ownerNotMatched: state.ownerNotMatched,
    alreadyChecked: state.alreadyChecked,
    ownerCheck: state.ownerCheck,
    vehicle: state.vehicle,
  );

  /// Back to the question, or to why the names did not match.
  void back() => state = state.ownerNotMatched
      ? VehicleConfirmState(
          step: ConfirmStep.notMatched,
          ownerNotMatched: true,
          alreadyChecked: state.alreadyChecked,
          ownerCheck: state.ownerCheck,
          vehicle: state.vehicle,
        )
      : const VehicleConfirmState();

  /// After the profile name changed: the question again.
  void startOver() {
    if (state.isBusy) return;
    state = const VehicleConfirmState();
  }

  Future<void> choose(VehicleRelationship relationship) async {
    if (state.isBusy) return;
    final previous = state;
    state = VehicleConfirmState(
      step: ConfirmStep.relationship,
      isBusy: true,
      ownerNotMatched: previous.ownerNotMatched,
      alreadyChecked: previous.alreadyChecked,
      ownerCheck: previous.ownerCheck,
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
        ownerNotMatched: previous.ownerNotMatched,
        alreadyChecked: previous.alreadyChecked,
        ownerCheck: previous.ownerCheck,
        vehicle: previous.vehicle,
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
