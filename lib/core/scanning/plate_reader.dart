import 'package:app/core/scanning/plate_scan_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Reads an Indian number plate with the camera, on the device, and
/// returns the registration numbers it could be, most likely first.
///
/// The server decides whether a number matches a booking; this only turns
/// what the camera saw into well-formed candidates.
abstract class PlateReader {
  /// Candidate numbers in [PlateNumbers.normalise]d form, or null when the
  /// person backed out or the camera could not be used.
  Future<List<String>?> read(BuildContext context);
}

/// The plate reader, or null where none is available: the gate then offers
/// typing the number only. Tests supply a fake.
final plateReaderProvider = Provider<PlateReader?>(
  (ref) => const CameraPlateReader(),
);

/// Reads the plate live: a full-screen camera viewfinder ([PlateScanScreen])
/// reads each frame with Google ML Kit on the device, nothing leaves the
/// phone and no picture is saved. Approved by the technical lead on
/// 4 December 2026 (ML Kit) and 16 December 2026 (the camera package).
class CameraPlateReader implements PlateReader {
  const CameraPlateReader();

  @override
  Future<List<String>?> read(BuildContext context) async {
    final plate = await Navigator.of(
      context,
    ).push(MaterialPageRoute<String>(builder: (_) => const PlateScanScreen()));
    return plate == null ? null : [plate];
  }
}

/// Accepts a plate only once the same number has been read in [required]
/// frames in a row, so one misread frame is never used.
class PlateStabilizer {
  PlateStabilizer({this.required = 3});

  final int required;
  String? _last;
  int _count = 0;

  /// Takes one frame's candidates (most likely first) and returns the plate
  /// once it is stable, otherwise null. A frame with no plate breaks the run.
  String? add(List<String> candidates) {
    final plate = candidates.firstOrNull;
    if (plate == null) {
      reset();
      return null;
    }
    if (plate == _last) {
      _count++;
    } else {
      _last = plate;
      _count = 1;
    }
    return _count >= required ? plate : null;
  }

  void reset() {
    _last = null;
    _count = 0;
  }
}

/// Indian registration numbers, as text recognition reads them.
abstract final class PlateNumbers {
  /// A state-series number: `KA01AB1234`, `DL3CAB1234`, `MH12A1`.
  static final stateSeries = RegExp(r'^[A-Z]{2}\d{1,2}[A-Z]{0,3}\d{1,4}$');

  /// A Bharat-series number: `22BH1234AB` (no I or O in the last letters).
  static final bharatSeries = RegExp(r'^\d{2}BH\d{4}[A-HJ-NP-Z]{1,2}$');

  /// Upper case with spaces, hyphens, dots and anything else that is not a
  /// letter or a digit removed.
  static String normalise(String text) =>
      text.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');

  static bool isValid(String number) =>
      stateSeries.hasMatch(number) || bharatSeries.hasMatch(number);

  // The same shapes, letting O and I stand where a digit belongs.
  static final _looseState = RegExp(
    r'^([A-Z]{2})([0-9OI]{1,2})([A-Z]{0,3}?)([0-9OI]{1,4})$',
  );
  static final _looseBharat = RegExp(
    r'^([0-9OI]{2})BH([0-9OI]{4})([A-Z]{1,2})$',
  );

  /// The number [text] most likely is, with O read as 0 and I as 1 where a
  /// digit belongs; null when it is not a plate.
  static String? fix(String text) {
    var number = normalise(text);
    // High-security plates print IND beside the number.
    if (number.startsWith('IND') && !isValid(number)) {
      number = number.substring(3);
    }
    if (isValid(number)) return number;

    if (_looseBharat.firstMatch(number) case final match?) {
      final fixed = '${_digits(match[1]!)}BH${_digits(match[2]!)}${match[3]}';
      if (bharatSeries.hasMatch(fixed)) return fixed;
    }
    if (_looseState.firstMatch(number) case final match?) {
      final fixed =
          '${match[1]}${_digits(match[2]!)}${match[3]}${_digits(match[4]!)}';
      if (stateSeries.hasMatch(fixed)) return fixed;
    }
    return null;
  }

  /// Every plate number found in recognised [text], most likely first:
  /// each line joined to the next (a plate printed on two lines), then each
  /// line alone, then the whole text. A number that is only part of a
  /// longer one found (`MH12` of `MH12AB1234`) is left out.
  static List<String> candidates(String text) {
    final lines = text
        .split(RegExp(r'[\r\n]+'))
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();
    final tries = [
      for (var i = 0; i + 1 < lines.length; i++) '${lines[i]}${lines[i + 1]}',
      ...lines,
      text,
    ];
    final found = <String>{};
    for (final attempt in tries) {
      if (fix(attempt) case final number?) found.add(number);
    }
    return [
      for (final number in found)
        if (!found.any((other) => other != number && other.contains(number)))
          number,
    ];
  }

  /// [number] spaced as it is printed: `KA 01 AB 1234`, `22 BH 1234 AB`.
  static String display(String number) {
    final match =
        RegExp(r'^(\d{2})(BH)(\d{4})([A-Z]{1,2})$').firstMatch(number) ??
        RegExp(
          r'^([A-Z]{2})(\d{1,2})([A-Z]{0,3})(\d{1,4})$',
        ).firstMatch(number);
    if (match == null) return number;
    return [
      for (var i = 1; i <= match.groupCount; i++)
        if (match[i]!.isNotEmpty) match[i]!,
    ].join(' ');
  }

  static String _digits(String text) =>
      text.replaceAll('O', '0').replaceAll('I', '1');
}
