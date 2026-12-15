import 'package:app/core/api/api_exception.dart';
import 'package:app/features/vehicles/data/models/vehicle.dart';
import 'package:app/features/vehicles/data/vehicles_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final vehiclesProvider =
    AsyncNotifierProvider.autoDispose<VehiclesNotifier, List<Vehicle>>(
      VehiclesNotifier.new,
    );

/// The customer's vehicles, default first. Every change is read back from
/// the API, which decides which vehicle is the default.
class VehiclesNotifier extends AutoDisposeAsyncNotifier<List<Vehicle>> {
  @override
  Future<List<Vehicle>> build() => ref.watch(vehiclesRepositoryProvider).list();

  /// Null when renamed; the failure otherwise.
  Future<ApiException?> rename(String id, String nickname) =>
      _change((repository) => repository.rename(id, nickname.trim()));

  Future<ApiException?> makeDefault(String id) =>
      _change((repository) => repository.makeDefault(id));

  Future<ApiException?> remove(String id) =>
      _change((repository) => repository.remove(id));

  Future<ApiException?> _change(
    Future<Object?> Function(VehiclesRepository repository) change,
  ) async {
    final repository = ref.read(vehiclesRepositoryProvider);
    try {
      await change(repository);
      state = AsyncData(await repository.list());
      return null;
    } on ApiException catch (failure) {
      return failure;
    }
  }
}
