import 'package:app/core/api/api_error_code.dart';
import 'package:app/core/api/api_exception.dart';
import 'package:app/core/files/picked_file.dart';
import 'package:app/features/owner/data/owner_repository.dart';
import 'package:app/features/owner/state/owner_facility_notifier.dart';
import 'package:app/features/parking_lot/data/models/facility_gate.dart';
import 'package:app/features/parking_lot/data/models/gate_type.dart';
import 'package:app/features/parking_lot/data/models/parking_photo.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The most gates a facility may have; the API refuses more.
const maxGates = 20;

/// The most photos of one amenity; the API refuses more.
const maxAmenityPhotos = 3;

final facilityGatesProvider = AsyncNotifierProvider.autoDispose
    .family<FacilityGatesNotifier, FacilityGatesState, String>(
      FacilityGatesNotifier.new,
    );

class FacilityGatesState {
  const FacilityGatesState({
    required this.gates,
    this.isBusy = false,
    this.failure,
  });

  final List<FacilityGate> gates;
  final bool isBusy;

  /// Why the last change from the list (a removal) was refused.
  final ApiException? failure;

  bool get isFull => gates.length >= maxGates;
}

/// A facility's gates. Adding or editing one throws [ApiException], so the
/// form can show the API's field errors; a removal keeps its failure in the
/// state. After each change the facility is read again, so its set-up
/// progress stays true.
class FacilityGatesNotifier
    extends AutoDisposeFamilyAsyncNotifier<FacilityGatesState, String> {
  @override
  Future<FacilityGatesState> build(String arg) async => FacilityGatesState(
    gates: await ref.watch(ownerRepositoryProvider).gates(arg),
  );

  Future<void> add({
    required String name,
    required GateType type,
    required double latitude,
    required double longitude,
    PickedFile? photo,
  }) async {
    await ref
        .read(ownerRepositoryProvider)
        .addGate(
          arg,
          name: name,
          type: type,
          latitude: latitude,
          longitude: longitude,
          photo: photo,
        );
    await _changed();
  }

  /// Saves what differs; a new [photo] replaces the old one, and
  /// [removePhoto] takes it away.
  Future<void> edit(
    FacilityGate gate, {
    required String name,
    required GateType type,
    required double latitude,
    required double longitude,
    PickedFile? photo,
    bool removePhoto = false,
  }) async {
    final repository = ref.read(ownerRepositoryProvider);
    try {
      final changed =
          name != gate.name ||
          type != gate.type ||
          latitude != gate.latitude ||
          longitude != gate.longitude;
      if (changed) {
        await repository.updateGate(
          arg,
          gate.id,
          name: name == gate.name ? null : name,
          type: type == gate.type ? null : type,
          latitude: latitude == gate.latitude ? null : latitude,
          longitude: longitude == gate.longitude ? null : longitude,
        );
      }
      if (photo != null) {
        await repository.setGatePhoto(arg, gate.id, photo);
      } else if (removePhoto && gate.photoUrl != null) {
        await repository.removeGatePhoto(arg, gate.id);
      }
    } finally {
      await _changed();
    }
  }

  Future<void> remove(String gateId) async {
    final current = state.valueOrNull;
    if (current == null || current.isBusy) return;
    state = AsyncData(FacilityGatesState(gates: current.gates, isBusy: true));
    try {
      await ref.read(ownerRepositoryProvider).deleteGate(arg, gateId);
      await _changed();
    } on ApiException catch (failure) {
      state = AsyncData(
        FacilityGatesState(gates: current.gates, failure: failure),
      );
    }
  }

  Future<void> _changed() async {
    ref.invalidate(ownerFacilityProvider(arg));
    try {
      final gates = await ref.read(ownerRepositoryProvider).gates(arg);
      state = AsyncData(FacilityGatesState(gates: gates));
    } on ApiException {
      // The change itself is reported by the caller; pull to refresh.
    }
  }
}

/// One amenity at one facility.
typedef AmenityRef = ({String facilityId, String code});

final amenityPhotosProvider = AsyncNotifierProvider.autoDispose
    .family<AmenityPhotosNotifier, AmenityPhotosState, AmenityRef>(
      AmenityPhotosNotifier.new,
    );

class AmenityPhotosState {
  const AmenityPhotosState({
    required this.photos,
    this.isBusy = false,
    this.failure,
    this.problem,
  });

  final List<ParkingPhoto> photos;
  final bool isBusy;
  final ApiException? failure;

  /// Why the chosen photo was not sent, when it was not.
  final PickProblem? problem;

  bool get isFull => photos.length >= maxAmenityPhotos;
}

/// The photos of one amenity the facility offers.
class AmenityPhotosNotifier
    extends AutoDisposeFamilyAsyncNotifier<AmenityPhotosState, AmenityRef> {
  @override
  Future<AmenityPhotosState> build(AmenityRef arg) async => AmenityPhotosState(
    photos: await ref
        .watch(ownerRepositoryProvider)
        .amenityPhotos(arg.facilityId, arg.code),
  );

  Future<void> add(PickedFile file) async {
    final current = state.valueOrNull;
    if (current == null || current.isBusy) return;
    if (file.sizeBytes > maxUploadBytes) {
      state = AsyncData(
        AmenityPhotosState(
          photos: current.photos,
          problem: PickProblem.tooLarge,
        ),
      );
      return;
    }
    await _change(
      current,
      () => ref
          .read(ownerRepositoryProvider)
          .addAmenityPhoto(arg.facilityId, arg.code, file),
    );
  }

  Future<void> remove(String photoId) async {
    final current = state.valueOrNull;
    if (current == null || current.isBusy) return;
    await _change(
      current,
      () => ref
          .read(ownerRepositoryProvider)
          .deleteAmenityPhoto(arg.facilityId, arg.code, photoId),
    );
  }

  void pickFailed(PickProblem problem) {
    final current = state.valueOrNull;
    if (current == null || current.isBusy) return;
    state = AsyncData(
      AmenityPhotosState(photos: current.photos, problem: problem),
    );
  }

  Future<void> _change(
    AmenityPhotosState current,
    Future<Object?> Function() change,
  ) async {
    state = AsyncData(AmenityPhotosState(photos: current.photos, isBusy: true));
    try {
      await change();
      final photos = await ref
          .read(ownerRepositoryProvider)
          .amenityPhotos(arg.facilityId, arg.code);
      ref.invalidate(ownerFacilityProvider(arg.facilityId));
      state = AsyncData(AmenityPhotosState(photos: photos));
    } on ApiException catch (failure) {
      state = AsyncData(
        AmenityPhotosState(photos: current.photos, failure: failure),
      );
    } on Object {
      state = AsyncData(
        AmenityPhotosState(
          photos: current.photos,
          failure: const ApiException(code: ApiErrorCode.unknown),
        ),
      );
    }
  }
}
