import 'package:app/core/api/api_client.dart';
import 'package:app/core/providers.dart';
import 'package:app/features/vehicles/data/models/vehicle.dart';
import 'package:app/features/vehicles/data/models/vehicle_size.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final vehiclesRepositoryProvider = Provider<VehiclesRepository>(
  (ref) => VehiclesRepository(ref.watch(apiClientProvider)),
);

/// The signed-in customer's vehicles. The API checks each number with the
/// RTO when it is added; the app never decides whether a vehicle is valid.
class VehiclesRepository {
  const VehiclesRepository(this._api);

  final ApiClient _api;

  /// Own vehicles, the default first. Not paginated (at most ten).
  Future<List<Vehicle>> list() async {
    final data = (await _api.get('/vehicles'))['data'];
    if (data is! List) return const [];
    return [
      for (final item in data)
        if (item is Map) Vehicle.fromJson(Map<String, dynamic>.from(item)),
    ];
  }

  Future<Vehicle> find(String id) async =>
      Vehicle.fromJson(ApiClient.object(await _api.get('/vehicles/$id')));

  /// Adds a vehicle by its registration number. [sizeClass] is sent only
  /// after the API answered `VEHICLE_SIZE_REQUIRED`.
  Future<Vehicle> add(
    String registrationNumber, {
    String? nickname,
    VehicleSize? sizeClass,
    String? idempotencyKey,
  }) async => Vehicle.fromJson(
    ApiClient.object(
      await _api.post(
        '/vehicles',
        body: {
          'registration_number': registrationNumber,
          'nickname': ?nickname,
          'size_class': ?sizeClass?.wire,
        },
        idempotencyKey: idempotencyKey,
      ),
    ),
  );

  /// Renames a vehicle; an empty [nickname] clears it.
  Future<Vehicle> rename(String id, String nickname) async => Vehicle.fromJson(
    ApiClient.object(
      await _api.patch(
        '/vehicles/$id',
        body: {'nickname': nickname.isEmpty ? null : nickname},
      ),
    ),
  );

  /// Makes the vehicle the one chosen first when booking.
  Future<Vehicle> makeDefault(String id) async => Vehicle.fromJson(
    ApiClient.object(
      await _api.patch('/vehicles/$id', body: {'is_default': true}),
    ),
  );

  Future<void> remove(String id) => _api.delete('/vehicles/$id');

  /// Says how the customer uses a vehicle that is not in their name.
  /// `VEHICLE_RELATIONSHIP_FIXED` when they are its name-matched owner.
  Future<Vehicle> setRelationship(
    String id,
    VehicleRelationship relationship,
  ) async => Vehicle.fromJson(
    ApiClient.object(
      await _api.put(
        '/vehicles/$id/relationship',
        body: {'relationship': relationship.wire},
      ),
    ),
  );

  /// Matches the RC owner's name with the customer's name (a billed RTO
  /// check). The answer says whether they are now the owner.
  /// `VEHICLE_OWNER_ALREADY_CHECKED` when it was checked before and the
  /// names did not match.
  Future<Vehicle> checkOwner(String id, {String? idempotencyKey}) async =>
      Vehicle.fromJson(
        ApiClient.object(
          await _api.post(
            '/vehicles/$id/owner-check',
            idempotencyKey: idempotencyKey,
          ),
        ),
      );

  /// Reports that someone else added the customer's vehicle.
  Future<MisuseReport> reportMisuse(String id, {String? note}) async =>
      MisuseReport.fromJson(
        ApiClient.object(
          await _api.post(
            '/vehicles/$id/misuse-reports',
            body: {'note': ?note},
          ),
        ),
      );
}
