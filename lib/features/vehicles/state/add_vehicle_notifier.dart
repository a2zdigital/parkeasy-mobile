import 'package:app/core/api/api_error_code.dart';
import 'package:app/core/api/api_exception.dart';
import 'package:app/core/api/idempotent_attempt.dart';
import 'package:app/core/providers.dart';
import 'package:app/features/vehicles/data/models/vehicle.dart';
import 'package:app/features/vehicles/data/models/vehicle_size.dart';
import 'package:app/features/vehicles/data/vehicles_repository.dart';
import 'package:app/features/vehicles/state/vehicles_notifier.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final addVehicleProvider =
    NotifierProvider.autoDispose<AddVehicleNotifier, AddVehicleState>(
      AddVehicleNotifier.new,
    );

class AddVehicleState {
  const AddVehicleState({
    this.isChecking = false,
    this.failure,
    this.sizeChoices = const [],
    this.saved,
  });

  /// The API is checking the number with the RTO.
  final bool isChecking;
  final ApiException? failure;

  /// Set when the RC did not say enough to know the car's size: the sizes
  /// the API offers, from `error.details.size_classes`.
  final List<VehicleSize> sizeChoices;

  /// The vehicle, once the API saved it.
  final Vehicle? saved;

  bool get needsSize => sizeChoices.isNotEmpty;
}

/// Adding a vehicle: the number is checked with the RTO by the API; when
/// the RC cannot tell the car's size the customer chooses one and the same
/// number is sent again with it.
class AddVehicleNotifier extends AutoDisposeNotifier<AddVehicleState> {
  String? _number;
  String? _nickname;
  VehicleSize? _size;

  /// The RTO check is billed: one key per attempt, reused on a retry.
  late final IdempotentAttempt _attempt = IdempotentAttempt(
    newKey: ref.read(idempotencyKeyFactoryProvider),
    wait: ref.read(retryDelayProvider),
  );

  @override
  AddVehicleState build() => const AddVehicleState();

  /// Checks and saves [number]. Spaces, hyphens and case do not matter.
  Future<void> submit(String number, {String? nickname}) async {
    if (state.isChecking) return;
    final cleaned = number.replaceAll(RegExp(r'[\s.\-]'), '').toUpperCase();
    final name = nickname?.trim();
    final label = name == null || name.isEmpty ? null : name;
    // Different details are a different request: a new key.
    if (cleaned != _number || label != _nickname) _attempt.reset();
    _number = cleaned;
    _nickname = label;
    _size = null;
    await _send();
  }

  /// Sends the same number again with the size the customer chose.
  Future<void> chooseSize(VehicleSize size) async {
    if (state.isChecking || _number == null) return;
    if (size != _size) _attempt.reset();
    _size = size;
    await _send(size: size);
  }

  /// Reads the saved vehicle again, after the customer said how it is
  /// theirs. Keeps what is shown if it cannot be read.
  Future<void> refreshSaved() async {
    final saved = state.saved;
    if (saved == null) return;
    try {
      final vehicle = await ref.read(vehiclesRepositoryProvider).find(saved.id);
      state = AddVehicleState(saved: vehicle);
    } on ApiException {
      // The list screen reads it again anyway.
    }
  }

  /// Back to typing a number.
  void startOver() {
    _number = null;
    _nickname = null;
    _attempt.reset();
    state = const AddVehicleState();
  }

  Future<void> _send({VehicleSize? size}) async {
    final number = _number!;
    final choices = state.sizeChoices;
    state = AddVehicleState(isChecking: true, sizeChoices: choices);
    try {
      final repository = ref.read(vehiclesRepositoryProvider);
      final vehicle = await _attempt.run(
        (key) => repository.add(
          number,
          nickname: _nickname,
          sizeClass: size,
          idempotencyKey: key,
        ),
      );
      ref.invalidate(vehiclesProvider);
      state = AddVehicleState(saved: vehicle);
    } on ApiException catch (failure) {
      if (failure.code == ApiErrorCode.vehicleSizeRequired) {
        final offered = _sizes(failure.details?['size_classes']);
        state = AddVehicleState(
          sizeChoices: offered.isEmpty ? VehicleSize.carSizes : offered,
        );
        return;
      }
      state = AddVehicleState(failure: failure, sizeChoices: choices);
    }
  }

  static List<VehicleSize> _sizes(Object? wires) => [
    if (wires is List)
      for (final wire in wires)
        if (VehicleSize.fromWire(wire) case final size?
            when size != VehicleSize.unknown)
          size,
  ];
}
