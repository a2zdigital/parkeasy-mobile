import 'dart:math' as math;

import 'package:flutter/painting.dart';

/// The app's one city, as building widths and heights. The widths are
/// parts of a 12-part block that repeats across wide screens; the heights
/// are shares of the tallest building. The sign-in steps paint it at night
/// and the signed-in pages by day.
abstract final class Skyline {
  /// The width the 12-part block is drawn at, at most: on wider screens it
  /// repeats rather than growing.
  static const double blockWidth = 480;

  // Illustration geometry, in parts of one twelfth of the block.
  static const _roof = Radius.circular(2);
  static const double _seam = 1; // overlap, so no gap shows between buildings
  static const double _windowStep = 0.32;
  static const double _windowWidth = 0.10;
  static const double _windowHeight = 0.14;

  /// Buildings lower than this share of the tallest have no windows.
  static const double _litFrom = 0.3;

  static const far = [
    (1.1, 0.50), (0.8, 0.78), (1.3, 0.42), (0.7, 0.92), (1.2, 0.60), //
    (0.9, 0.36), (1.0, 0.70), (0.8, 1.00), (1.4, 0.52), (0.9, 0.82),
    (1.9, 0.46),
  ];
  static const near = [
    (1.6, 0.46), (1.0, 0.64), (1.8, 0.24), (2.6, 0.14), (1.6, 0.20), //
    (1.0, 0.42), (1.2, 0.68), (1.2, 0.38),
  ];

  /// Paints [block] across [width], standing on [horizon]. [windows] lights
  /// a fixed scatter of windows: the same ones every time.
  static void paint(
    Canvas canvas, {
    required double width,
    required double horizon,
    required double tallest,
    required List<(double, double)> block,
    required Color color,
    Color? windows,
  }) {
    final unit = math.min(width, blockWidth) / 12;
    final fill = Paint()..color = color;

    var left = 0.0;
    for (var i = 0; left < width; i++) {
      final (units, share) = block[i % block.length];
      final building = units * unit;
      final top = horizon - tallest * share;
      canvas.drawRRect(
        RRect.fromLTRBAndCorners(
          left,
          top,
          left + building + _seam,
          horizon,
          topLeft: _roof,
          topRight: _roof,
        ),
        fill,
      );

      if (windows != null && share > _litFrom) {
        final window = Paint()..color = windows;
        final step = unit * _windowStep;
        final pane = Size(unit * _windowWidth, unit * _windowHeight);
        var row = 0;
        for (var y = top + step; y < horizon - step; y += step, row++) {
          var column = 0;
          for (
            var x = left + step * 0.7;
            x < left + building - step * 0.6;
            x += step, column++
          ) {
            if ((row * 31 + column * 17 + row * column * 7 + i * 13) % 11 < 3) {
              canvas.drawRect(Offset(x, y) & pane, window);
            }
          }
        }
      }
      left += building;
    }
  }
}
