import 'package:app/features/parking_lot/data/models/allocation_mode.dart';
import 'package:app/features/parking_lot/data/models/code_name.dart';
import 'package:app/features/parking_lot/data/models/pool_rate.dart';
import 'package:app/features/vehicles/data/models/vehicle_size.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'inventory_pool.freezed.dart';
part 'inventory_pool.g.dart';

/// The spaces a facility offers for one vehicle type, and their rates.
@freezed
abstract class InventoryPool with _$InventoryPool {
  const factory InventoryPool({
    required String id,
    required CodeName vehicleType,
    @JsonKey(unknownEnumValue: AllocationMode.unknown)
    @Default(AllocationMode.pooled)
    AllocationMode allocationMode,
    required int capacity,

    /// The largest car the pool takes (`suv` when the owner has not set
    /// it); null for a pool that is not for cars.
    @JsonKey(unknownEnumValue: VehicleSize.unknown)
    VehicleSize? largestVehicleSize,
    @Default(true) bool isActive,
    @Default(<PoolRate>[]) List<PoolRate> rates,
  }) = _InventoryPool;

  factory InventoryPool.fromJson(Map<String, dynamic> json) =>
      _$InventoryPoolFromJson(json);
}
