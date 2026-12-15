import 'package:app/core/money/money.dart';

/// How many spaces a facility on the map has free, as the API judges it.
enum MarkerAvailability {
  available('available'),
  limited('limited'),
  full('full'),

  /// No live count: no time window was given, or the facility has none.
  unknown('unknown');

  const MarkerAvailability(this.wire);

  final String wire;

  static MarkerAvailability fromWire(Object? value) => values.firstWhere(
    (availability) => availability.wire == value,
    orElse: () => MarkerAvailability.unknown,
  );
}

/// One facility on the map, from `GET /parking-lots/map`: only what a pin
/// and its card show. The facility's page loads the rest.
class ParkingLotMarker {
  const ParkingLotMarker({
    required this.id,
    required this.name,
    required this.latitude,
    required this.longitude,
    required this.availability,
    this.fromHourlyRate,
    this.spacesLeft,
    this.rating,
    this.ratingCount = 0,
    this.acceptsOnlinePayment = false,
  });

  /// Throws a [FormatException] or a [TypeError] for a malformed item.
  factory ParkingLotMarker.fromJson(Map<String, dynamic> json) {
    final currency = json['currency'] as String? ?? 'INR';
    final rate = json['from_hourly_rate'];
    final rating = json['rating'];
    return ParkingLotMarker(
      id: json['id'] as String,
      name: json['name'] as String,
      latitude: (json['latitude'] as num).toDouble(),
      longitude: (json['longitude'] as num).toDouble(),
      fromHourlyRate: rate == null ? null : Money.parse('$rate', currency),
      availability: MarkerAvailability.fromWire(json['availability']),
      spacesLeft: (json['spaces_left'] as num?)?.toInt(),
      // A decimal string such as "4.3"; shown as sent, never rounded again.
      rating: rating == null ? null : '$rating',
      ratingCount: (json['rating_count'] as num?)?.toInt() ?? 0,
      acceptsOnlinePayment: json['accepts_online_payment'] as bool? ?? false,
    );
  }

  final String id;
  final String name;
  final double latitude;
  final double longitude;

  /// The lowest hourly rate; null when the facility only has daily rates.
  final Money? fromHourlyRate;
  final MarkerAvailability availability;

  /// Free spaces for the window searched; null without a window.
  final int? spacesLeft;
  final String? rating;
  final int ratingCount;
  final bool acceptsOnlinePayment;
}

/// What one map search found.
class MarkerResult {
  const MarkerResult({
    required this.markers,
    required this.truncated,
    required this.maxMarkers,
  });

  final List<ParkingLotMarker> markers;

  /// More facilities are in view than the API sends ([maxMarkers]).
  final bool truncated;
  final int maxMarkers;
}
