import 'package:app/features/parking_lot/data/models/code_name.dart';

/// How full one vehicle type (or the whole facility) is, as the API counts
/// it. The app never works these numbers out itself.
class OccupancyCounts {
  const OccupancyCounts({
    required this.capacity,
    required this.bookedUpcoming,
    required this.parkedNow,
    required this.parkedApp,
    required this.parkedWalkIn,
    required this.freeNow,
  });

  static OccupancyCounts fromJson(Object? json) {
    final map = json is Map ? json : const <String, Object?>{};
    int read(String key) => switch (map[key]) {
      final int value => value,
      final num value => value.toInt(),
      _ => 0,
    };
    return OccupancyCounts(
      capacity: read('capacity'),
      bookedUpcoming: read('booked_upcoming'),
      parkedNow: read('parked_now'),
      parkedApp: read('parked_app'),
      parkedWalkIn: read('parked_walk_in'),
      freeNow: read('free_now'),
    );
  }

  final int capacity;

  /// App bookings arriving within the next [Occupancy.upcomingHours].
  final int bookedUpcoming;
  final int parkedNow;
  final int parkedApp;
  final int parkedWalkIn;
  final int freeNow;

  bool get isFull => freeNow <= 0;
}

/// One vehicle type's spaces at the facility, and how full they are.
class PoolOccupancy {
  const PoolOccupancy({
    required this.poolId,
    required this.vehicleType,
    required this.counts,
  });

  final String poolId;
  final CodeName vehicleType;
  final OccupancyCounts counts;
}

/// How full a facility is right now, from
/// `GET /owner/parking-lots/{lot}/occupancy`.
class Occupancy {
  const Occupancy({
    required this.parkingLotId,
    required this.asOf,
    required this.upcomingHours,
    required this.pools,
    required this.total,
  });

  static Occupancy fromJson(Map<String, dynamic> json) {
    final pools = json['pools'];
    final hours = json['upcoming_hours'];
    return Occupancy(
      parkingLotId: json['parking_lot_id']?.toString() ?? '',
      asOf: switch (json['as_of']) {
        final String value => DateTime.tryParse(value)?.toUtc(),
        _ => null,
      },
      upcomingHours: hours is num ? hours.toInt() : 2,
      pools: [
        if (pools is List)
          for (final pool in pools)
            if (pool is Map)
              PoolOccupancy(
                poolId: pool['pool_id']?.toString() ?? '',
                vehicleType: _vehicleType(pool['vehicle_type']),
                counts: OccupancyCounts.fromJson(pool),
              ),
      ],
      total: OccupancyCounts.fromJson(json['total']),
    );
  }

  /// The vehicle type as a code and a name: the API may send the object or
  /// the code alone.
  static CodeName _vehicleType(Object? json) => switch (json) {
    {'code': final String code, 'name': final String name} => CodeName(
      code: code,
      name: name,
    ),
    {'code': final String code} => CodeName(code: code, name: _title(code)),
    final String code => CodeName(code: code, name: _title(code)),
    _ => const CodeName(code: '', name: ''),
  };

  static String _title(String code) => code
      .split('_')
      .where((word) => word.isNotEmpty)
      .map((word) => '${word[0].toUpperCase()}${word.substring(1)}')
      .join(' ');

  final String parkingLotId;
  final DateTime? asOf;

  /// How far ahead "arriving" looks, in hours.
  final int upcomingHours;
  final List<PoolOccupancy> pools;
  final OccupancyCounts total;
}
