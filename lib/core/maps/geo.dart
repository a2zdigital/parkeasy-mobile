import 'dart:math' as math;

import 'package:app/core/maps/location_picker.dart';

/// Distances and rough travel times on the ground, without a routing
/// service. Pure functions, so they are tested without a device.
abstract final class Geo {
  static const double _earthRadiusMetres = 6371000;

  /// Within this many metres of the facility the customer has arrived.
  static const double arrivalMetres = 100;

  /// Assumed average city speeds for the "approx." time, in km/h. A
  /// straight line at these speeds; never a road route.
  static const double carSpeedKmh = 20;
  static const double twoWheelerSpeedKmh = 25;

  /// The great-circle distance from [from] to [to], in metres.
  static double distanceMetres(MapPoint from, MapPoint to) {
    double rad(double degrees) => degrees * math.pi / 180;
    final dLat = rad(to.latitude - from.latitude);
    final dLng = rad(to.longitude - from.longitude);
    final a =
        math.pow(math.sin(dLat / 2), 2) +
        math.cos(rad(from.latitude)) *
            math.cos(rad(to.latitude)) *
            math.pow(math.sin(dLng / 2), 2);
    return 2 * _earthRadiusMetres * math.asin(math.min(1, math.sqrt(a)));
  }

  /// Whether [distanceMetres] counts as arrived.
  static bool hasArrived(double distanceMetres) =>
      distanceMetres <= arrivalMetres;

  /// A rough time to cover [distanceMetres] at the assumed city speed,
  /// rounded up to whole minutes, at least one.
  static Duration approxTravelTime(
    double distanceMetres, {
    required bool twoWheeler,
  }) {
    final speedMetresPerMinute =
        (twoWheeler ? twoWheelerSpeedKmh : carSpeedKmh) * 1000 / 60;
    final minutes = (distanceMetres / speedMetresPerMinute).ceil();
    return Duration(minutes: math.max(1, minutes));
  }
}
