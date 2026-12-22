import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

/// Why the device's position could not be read.
enum LocationFailure {
  /// Location is switched off in the phone's settings.
  serviceOff,

  /// The user said no this time; asking again is allowed.
  denied,

  /// The user said "never"; only the app's settings page can change it.
  deniedForever,

  /// The phone could not get a fix in time, or reported an error.
  unavailable,
}

class LocationException implements Exception {
  const LocationException(this.failure);

  final LocationFailure failure;
}

/// Whether the app may read the location, without asking.
enum LocationAccess {
  /// Allowed already.
  granted,

  /// Not decided yet, or refused this time: asking shows the phone's
  /// permission prompt.
  undecided,

  /// The user said "never"; only the app's settings page can change it.
  deniedForever,
}

/// Where the phone is, to search for parking nearby.
typedef DevicePosition = ({double latitude, double longitude});

/// Where the phone is as exactly as it can tell, and how sure it is: the
/// radius in metres the true position is likely within.
typedef PrecisePosition = ({
  double latitude,
  double longitude,
  double accuracyMetres,
});

/// The phone's location. Read when the user asks for it, once when
/// Explore's map first opens (to centre it), and when an owner takes a
/// facility photo (sent with the photo, to show it was taken there); only
/// while the app is open.
abstract class LocationService {
  /// Asks for permission when needed. Throws [LocationException].
  Future<DevicePosition> current();

  /// The best fix the phone can give now, with its accuracy, for stamping
  /// a photo taken at a facility. Asks for permission when needed. Throws
  /// [LocationException].
  Future<PrecisePosition> precise();

  /// What the phone's permission allows now. Never shows a prompt.
  Future<LocationAccess> access();

  /// The phone's position as it moves, for the "Get there" map: a new one
  /// only after moving [distanceFilterMetres]. Never asks for permission;
  /// call [current] first. Listen only while the screen is visible and
  /// cancel when it is not, so the GPS is off otherwise.
  Stream<DevicePosition> watch({int distanceFilterMetres = 20});

  /// Opens this app's page in the phone's settings.
  Future<void> openSettings();
}

final locationServiceProvider = Provider<LocationService>(
  (ref) => const GeolocatorLocationService(),
);

class GeolocatorLocationService implements LocationService {
  const GeolocatorLocationService();

  @override
  Future<LocationAccess> access() async =>
      switch (await Geolocator.checkPermission()) {
        LocationPermission.denied => LocationAccess.undecided,
        LocationPermission.deniedForever => LocationAccess.deniedForever,
        LocationPermission.whileInUse ||
        LocationPermission.always ||
        LocationPermission.unableToDetermine => LocationAccess.granted,
      };

  @override
  Future<DevicePosition> current() async {
    final position = await _read(LocationAccuracy.medium);
    return (latitude: position.latitude, longitude: position.longitude);
  }

  @override
  Future<PrecisePosition> precise() async {
    final position = await _read(LocationAccuracy.best);
    return (
      latitude: position.latitude,
      longitude: position.longitude,
      accuracyMetres: position.accuracy,
    );
  }

  Future<Position> _read(LocationAccuracy accuracy) async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const LocationException(LocationFailure.serviceOff);
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    switch (permission) {
      case LocationPermission.denied:
        throw const LocationException(LocationFailure.denied);
      case LocationPermission.deniedForever:
        throw const LocationException(LocationFailure.deniedForever);
      case LocationPermission.whileInUse ||
          LocationPermission.always ||
          LocationPermission.unableToDetermine:
        break;
    }

    try {
      // Street-level accuracy is enough to find parking nearby; a photo's
      // stamp asks for the best the phone has.
      return await Geolocator.getCurrentPosition(
        locationSettings: LocationSettings(
          accuracy: accuracy,
          timeLimit: const Duration(seconds: 20),
        ),
      );
    } on TimeoutException {
      throw const LocationException(LocationFailure.unavailable);
    } on Exception {
      throw const LocationException(LocationFailure.unavailable);
    }
  }

  @override
  Stream<DevicePosition> watch({int distanceFilterMetres = 20}) =>
      Geolocator.getPositionStream(
        locationSettings: LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: distanceFilterMetres,
        ),
      ).map(
        (position) =>
            (latitude: position.latitude, longitude: position.longitude),
      );

  @override
  Future<void> openSettings() async {
    await Geolocator.openAppSettings();
  }
}
