import 'dart:io';

import 'package:app/core/files/picked_file.dart';
import 'package:app/core/location/location_service.dart';
import 'package:app/core/providers.dart';
import 'package:app/core/time/iso_timestamp.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart'
    show ImagePicker, ImageSource, XFile;

/// A photo just taken with the phone's camera, with where and when it was
/// taken. Facility, gate and amenity photos are only ever these: the API
/// checks the photo was taken at the facility, and recently.
class LocatedPhoto {
  const LocatedPhoto({
    required this.file,
    required this.latitude,
    required this.longitude,
    required this.accuracyMetres,
    required this.capturedAt,
  });

  final PickedFile file;
  final double latitude;
  final double longitude;

  /// How far off the position may be, in metres, as the phone reports it.
  final double accuracyMetres;
  final DateTime capturedAt;

  /// The stamp as multipart fields, each name after [prefix]: `latitude`,
  /// `longitude`, `captured_at` and `accuracy_m`, or `photo_latitude` and
  /// so on when a gate is created with its photo.
  Map<String, String> fields({String prefix = ''}) => {
    '${prefix}latitude': latitude.toStringAsFixed(7),
    '${prefix}longitude': longitude.toStringAsFixed(7),
    '${prefix}captured_at': isoTimestampWithOffset(capturedAt),
    '${prefix}accuracy_m': accuracyMetres.toStringAsFixed(1),
  };
}

/// Why no photo came back. The screen explains each, and offers the
/// phone's settings where only they can help.
enum CaptureProblem {
  /// The person said no to location this time; asking again is allowed.
  locationDenied,

  /// The person said "never" to location: only the settings can change it.
  locationBlocked,

  /// Location is switched off on the phone.
  locationOff,

  /// The phone could not tell where it is just now.
  locationUnavailable,

  /// No camera, or the person refused it.
  cameraUnavailable,

  /// Over [maxUploadBytes] even after the camera's compression.
  tooLarge,
}

class CaptureException implements Exception {
  const CaptureException(this.problem);

  final CaptureProblem problem;

  /// Whether the phone's settings page is the way out.
  bool get needsSettings =>
      problem == CaptureProblem.locationBlocked ||
      problem == CaptureProblem.locationOff;
}

/// The phone's camera, for one photo. Never the gallery. Behind an
/// interface so tests supply a photo without a camera.
abstract interface class CameraService {
  /// Null when the person backs out. Throws [CaptureException] with
  /// [CaptureProblem.cameraUnavailable] or [CaptureProblem.tooLarge].
  Future<PickedFile?> takePhoto();
}

final cameraServiceProvider = Provider<CameraService>(
  (ref) => const ImagePickerCameraService(),
);

/// Takes one photo with image_picker (already used for the plate reader),
/// reads it into memory and deletes the camera's copy.
class ImagePickerCameraService implements CameraService {
  const ImagePickerCameraService();

  @override
  Future<PickedFile?> takePhoto() async {
    final XFile? photo;
    try {
      photo = await ImagePicker().pickImage(
        source: ImageSource.camera,
        maxWidth: 2000,
        imageQuality: 85,
        requestFullMetadata: false,
      );
    } on PlatformException catch (error) {
      if (kDebugMode) debugPrint('Camera failed: ${error.code}');
      throw const CaptureException(CaptureProblem.cameraUnavailable);
    }
    if (photo == null) return null;
    try {
      final bytes = await photo.readAsBytes();
      if (bytes.length > maxUploadBytes) {
        throw const CaptureException(CaptureProblem.tooLarge);
      }
      // The camera writes JPEG; a name with its extension reads better.
      final name = photo.name.contains('.') ? photo.name : '${photo.name}.jpg';
      return PickedFile(name: name, bytes: bytes);
    } on FileSystemException {
      throw const CaptureException(CaptureProblem.cameraUnavailable);
    } finally {
      try {
        await File(photo.path).delete();
      } on FileSystemException {
        // Already gone.
      }
    }
  }
}

final photoCaptureProvider = Provider<PhotoCapture>(
  (ref) => PhotoCapture(
    camera: ref.watch(cameraServiceProvider),
    location: ref.watch(locationServiceProvider),
    clock: ref.watch(clockProvider),
  ),
);

/// Takes a photo and stamps it with the phone's position and the time.
///
/// Location is checked before the camera opens, so a person who has
/// blocked it is told before taking a photo that could not be sent; the
/// position itself is read right after the photo, where it was taken.
class PhotoCapture {
  const PhotoCapture({
    required CameraService camera,
    required LocationService location,
    required DateTime Function() clock,
  }) : _camera = camera,
       _location = location,
       _clock = clock;

  final CameraService _camera;
  final LocationService _location;
  final DateTime Function() _clock;

  /// Null when the person backs out of the camera. Throws
  /// [CaptureException].
  Future<LocatedPhoto?> capture() async {
    if (await _location.access() == LocationAccess.deniedForever) {
      throw const CaptureException(CaptureProblem.locationBlocked);
    }
    final file = await _camera.takePhoto();
    if (file == null) return null;
    final capturedAt = _clock();
    try {
      final position = await _location.precise();
      return LocatedPhoto(
        file: file,
        latitude: position.latitude,
        longitude: position.longitude,
        accuracyMetres: position.accuracyMetres,
        capturedAt: capturedAt,
      );
    } on LocationException catch (error) {
      throw CaptureException(switch (error.failure) {
        LocationFailure.denied => CaptureProblem.locationDenied,
        LocationFailure.deniedForever => CaptureProblem.locationBlocked,
        LocationFailure.serviceOff => CaptureProblem.locationOff,
        LocationFailure.unavailable => CaptureProblem.locationUnavailable,
      });
    }
  }

  /// Opens this app's page in the phone's settings.
  Future<void> openSettings() => _location.openSettings();
}
