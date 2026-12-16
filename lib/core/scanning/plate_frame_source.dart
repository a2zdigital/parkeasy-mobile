import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart' show Geolocator;
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

/// Why the camera could not be used for reading a plate.
enum PlateCameraFailure {
  /// The person refused camera access, or it is blocked in settings.
  denied,

  /// No camera, or it could not be opened.
  unavailable,
}

class PlateCameraException implements Exception {
  const PlateCameraException(this.failure);

  final PlateCameraFailure failure;

  @override
  String toString() => 'PlateCameraException($failure)';
}

/// The live camera behind the number-plate scanner: a preview, and the text
/// read on the device from each frame it processes. Tests supply a fake.
abstract class PlateFrameSource {
  /// Opens the camera and starts reading frames. Throws
  /// [PlateCameraException] when the camera cannot be used.
  Future<void> start();

  /// The text read in each processed frame, inside the guide, one line per
  /// line of the plate.
  Stream<String> get frames;

  /// The live (or frozen) camera picture, filling its box.
  Widget buildPreview(BuildContext context);

  /// Turns the torch on or off; returns whether it is on afterwards.
  Future<bool> setTorch({required bool on});

  /// Stops reading frames and holds the picture still.
  Future<void> freeze();

  /// Undoes [freeze].
  Future<void> resume();

  /// Releases the camera (the app went to the background); [start] opens it
  /// again.
  Future<void> stop();

  /// Releases everything. The source is not used again.
  Future<void> dispose();

  /// Opens this app's page in the phone's settings.
  Future<void> openSettings();
}

/// Makes a fresh frame source for each scan. Tests override it.
final plateFrameSourceProvider = Provider<PlateFrameSource Function()>(
  (ref) => CameraPlateFrameSource.new,
);

/// The back camera through the camera package, each frame read by Google
/// ML Kit text recognition on the device: no picture is saved or sent.
/// At most one frame is being read at a time, and at most four a second.
class CameraPlateFrameSource implements PlateFrameSource {
  CameraPlateFrameSource();

  static const _interval = Duration(milliseconds: 250);

  final _frames = StreamController<String>.broadcast();
  CameraController? _controller;
  TextRecognizer? _recognizer;
  bool _inFlight = false;
  DateTime _last = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  Stream<String> get frames => _frames.stream;

  @override
  Future<void> start() async {
    if (_controller != null) return;
    final List<CameraDescription> cameras;
    try {
      cameras = await availableCameras();
    } on CameraException catch (error) {
      throw PlateCameraException(_failure(error));
    }
    final camera =
        cameras
            .where((c) => c.lensDirection == CameraLensDirection.back)
            .firstOrNull ??
        cameras.firstOrNull;
    if (camera == null) {
      throw const PlateCameraException(PlateCameraFailure.unavailable);
    }

    // High (720p) is sharp enough for a plate an arm's length away and
    // light enough to read four frames a second on a mid-range phone.
    final controller = CameraController(
      camera,
      ResolutionPreset.high,
      enableAudio: false,
      imageFormatGroup: Platform.isIOS
          ? ImageFormatGroup.bgra8888
          : ImageFormatGroup.nv21,
    );
    try {
      await controller.initialize();
    } on CameraException catch (error) {
      await controller.dispose();
      throw PlateCameraException(_failure(error));
    }
    _controller = controller;
    _recognizer ??= TextRecognizer();
    await _startStream(controller);
  }

  Future<void> _startStream(CameraController controller) async {
    if (controller.value.isStreamingImages) return;
    await controller.startImageStream((image) => _onImage(controller, image));
  }

  void _onImage(CameraController controller, CameraImage image) {
    final now = DateTime.now();
    if (_inFlight || now.difference(_last) < _interval) return;
    _inFlight = true;
    _last = now;
    unawaited(_read(controller.description.sensorOrientation, image));
  }

  Future<void> _read(int sensorOrientation, CameraImage image) async {
    try {
      final recognizer = _recognizer;
      final input = _inputImage(image, sensorOrientation);
      if (recognizer == null || input == null) return;
      final recognised = await recognizer.processImage(input);
      if (_frames.isClosed) return;
      final size = input.metadata!.size;
      final rotated =
          input.metadata!.rotation == InputImageRotation.rotation90deg ||
          input.metadata!.rotation == InputImageRotation.rotation270deg;
      _frames.add(
        textInGuide([
          for (final block in recognised.blocks)
            for (final line in block.lines) (line.text, line.boundingBox),
        ], rotated ? Size(size.height, size.width) : size),
      );
    } on PlatformException {
      // A frame that could not be read; the next one will be.
    } finally {
      _inFlight = false;
    }
  }

  /// The frame as ML Kit takes it: NV21 in one plane on Android, BGRA on
  /// iOS. The back camera's sensor orientation turns it upright for a phone
  /// held in portrait.
  static InputImage? _inputImage(CameraImage image, int sensorOrientation) {
    final rotation = InputImageRotationValue.fromRawValue(sensorOrientation);
    final format = InputImageFormatValue.fromRawValue(image.format.raw as int);
    if (rotation == null || format == null || image.planes.length != 1) {
      return null;
    }
    final expected = Platform.isIOS
        ? InputImageFormat.bgra8888
        : InputImageFormat.nv21;
    if (format != expected) return null;
    final plane = image.planes.first;
    return InputImage.fromBytes(
      bytes: plane.bytes,
      metadata: InputImageMetadata(
        size: Size(image.width.toDouble(), image.height.toDouble()),
        rotation: rotation,
        format: format,
        bytesPerRow: plane.bytesPerRow,
      ),
    );
  }

  @override
  Widget buildPreview(BuildContext context) {
    final controller = _controller;
    final size = controller?.value.previewSize;
    if (controller == null || size == null) return const SizedBox.expand();
    // The preview size is in landscape; the screen is portrait.
    return ClipRect(
      child: FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          width: size.height,
          height: size.width,
          child: CameraPreview(controller),
        ),
      ),
    );
  }

  @override
  Future<bool> setTorch({required bool on}) async {
    final controller = _controller;
    if (controller == null) return false;
    try {
      await controller.setFlashMode(on ? FlashMode.torch : FlashMode.off);
      return on;
    } on CameraException {
      return false;
    }
  }

  @override
  Future<void> freeze() async {
    final controller = _controller;
    if (controller == null) return;
    if (controller.value.isStreamingImages) await controller.stopImageStream();
    await controller.pausePreview();
  }

  @override
  Future<void> resume() async {
    final controller = _controller;
    if (controller == null) return;
    await controller.resumePreview();
    await _startStream(controller);
  }

  @override
  Future<void> stop() async {
    final controller = _controller;
    _controller = null;
    if (controller == null) return;
    // The image stream is stopped before the camera is released.
    if (controller.value.isStreamingImages) {
      try {
        await controller.stopImageStream();
      } on CameraException {
        // Already stopped by the platform.
      }
    }
    await controller.dispose();
  }

  @override
  Future<void> dispose() async {
    await stop();
    await _recognizer?.close();
    _recognizer = null;
    await _frames.close();
  }

  @override
  Future<void> openSettings() async {
    await Geolocator.openAppSettings();
  }

  static PlateCameraFailure _failure(CameraException error) =>
      error.code.startsWith('CameraAccess')
      ? PlateCameraFailure.denied
      : PlateCameraFailure.unavailable;
}

/// The text of the [lines] read in the middle band of an upright frame of
/// [size], where the guide is, top to bottom, one per line. Text elsewhere
/// in the picture (shop signs, stickers) is left out.
@visibleForTesting
String textInGuide(List<(String, Rect)> lines, Size size) {
  final guide = Rect.fromLTRB(
    size.width * 0.04,
    size.height * 0.3,
    size.width * 0.96,
    size.height * 0.7,
  );
  final inside = lines.where((line) => guide.contains(line.$2.center)).toList()
    ..sort((a, b) => a.$2.top.compareTo(b.$2.top));
  return inside.map((line) => line.$1).join('\n');
}
