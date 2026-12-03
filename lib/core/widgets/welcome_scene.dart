import 'dart:math' as math;

import 'package:app/core/theme/app_colors.dart';
import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/widgets/skyline.dart';
import 'package:flutter/material.dart';

/// The backdrop of the welcome, sign-in and sign-up screens, after the
/// brand board: a city at night and, on welcome, a lit parking floor. Drawn in code, so it is sharp at every size,
/// needs no photo, and uses only the colour tokens. It never moves and
/// says nothing, so a screen reader skips it.
class WelcomeScene extends StatelessWidget {
  const WelcomeScene({
    this.skylineOnly = false,
    this.cityHeight = 0,
    super.key,
  });

  /// For a header: the sky with a low city along its foot, no floor.
  final bool skylineOnly;

  /// With [skylineOnly]: how tall the city is, with its base that the
  /// sheet covers. Zero leaves the plain night sky.
  final double cityHeight;

  /// How much of a header's foot the city takes, with the sheet edge
  /// that covers its base.
  static double skylineHeight({required bool compact}) =>
      AppRadius.sheet + (compact ? AppSpace.xl : AppSize.headerMark);

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: RepaintBoundary(
      child: CustomPaint(
        painter: _ScenePainter(
          context.colors,
          skylineOnly: skylineOnly,
          cityHeight: cityHeight,
        ),
        size: Size.infinite,
      ),
    ),
  );
}

class _ScenePainter extends CustomPainter {
  const _ScenePainter(
    this.colors, {
    required this.skylineOnly,
    required this.cityHeight,
  });

  final AppColors colors;
  final bool skylineOnly;
  final double cityHeight;

  /// Where the city meets the ground, as a share of the height.
  static const double _horizon = 0.69;

  // Illustration values of this one painting. They are its proportions and
  // light, not design tokens: nothing else draws with them.
  static const double _glowOpacity = 0.28;
  static const double _windowOpacity = 0.4;
  static const double _bayLineOpacity = 0.30;
  static const double _stripHalfHeight = 1;
  static const double _stripGlowSpread = 3;
  static const double _stripGlowBlur = 8;

  /// [amount] of the brand blue mixed into the navy.
  Color _blue(double amount) =>
      Color.lerp(colors.brandNavy, colors.primary, amount)!;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas.clipRect(Offset.zero & size);

    if (skylineOnly) {
      _sky(canvas, size, size.height);
      if (cityHeight <= 0) return;
      final share = cityHeight / size.height;
      _city(
        canvas,
        size,
        size.height,
        Skyline.far,
        share,
        _blue(0.22),
        lit: false,
      );
      _city(
        canvas,
        size,
        size.height,
        Skyline.near,
        share * 0.85,
        _blue(0.07),
        lit: true,
      );
      return;
    }

    final horizon = size.height * _horizon;

    _sky(canvas, size, horizon);
    _city(canvas, size, horizon, Skyline.far, 0.17, _blue(0.22), lit: false);
    _city(canvas, size, horizon, Skyline.near, 0.12, _blue(0.07), lit: true);
    _floor(canvas, size, horizon);
  }

  void _sky(Canvas canvas, Size size, double horizon) {
    final sky = Rect.fromLTWH(0, 0, size.width, horizon);
    canvas
      ..drawRect(Offset.zero & size, Paint()..color = colors.brandNavy)
      ..drawRect(
        sky,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [colors.brandNavy, _blue(0.10), _blue(0.46)],
            stops: const [0, 0.5, 1],
          ).createShader(sky),
      );

    // A soft light behind the mark.
    final center = Offset(
      size.width / 2,
      size.height * (skylineOnly ? 0.28 : 0.31),
    );
    // A header is short and wide: its light spreads across the width,
    // or it would be a small spot.
    final radius = skylineOnly
        ? math.min(size.width, AppSize.contentWidth) * 0.5
        : math.min(size.width, size.height) * 0.6;
    final glow = Rect.fromCircle(center: center, radius: radius);
    canvas.drawRect(
      glow,
      Paint()
        ..shader = RadialGradient(
          colors: [
            colors.primary.withValues(alpha: _glowOpacity),
            colors.primary.withValues(alpha: 0),
          ],
        ).createShader(glow),
    );
  }

  void _city(
    Canvas canvas,
    Size size,
    double horizon,
    List<(double, double)> block,
    double height,
    Color color, {
    required bool lit,
  }) {
    Skyline.paint(
      canvas,
      width: size.width,
      horizon: horizon,
      tallest: size.height * height,
      block: block,
      color: color,
      windows: lit
          ? Color.lerp(
              colors.primary,
              colors.onNavy,
              0.55,
            )!.withValues(alpha: _windowOpacity)
          : null,
    );
  }

  void _floor(Canvas canvas, Size size, double horizon) {
    final floor = Rect.fromLTRB(0, horizon, size.width, size.height);
    final vanishing = Offset(size.width / 2, horizon - floor.height * 0.12);

    canvas
      ..save()
      ..clipRect(floor)
      ..drawRect(
        floor,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [_blue(0.34), _blue(0.08), colors.brandNavy],
            stops: const [0, 0.35, 0.7],
          ).createShader(floor),
      );

    // Bay lines that run towards the city and fade out before the buttons.
    final fade = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        colors.onNavy.withValues(alpha: _bayLineOpacity),
        colors.onNavy.withValues(alpha: 0),
      ],
      stops: const [0, 0.36],
    ).createShader(floor);
    final line = Paint()..shader = fade;
    final spacing = math.min(size.width, Skyline.blockWidth) * 0.95;
    final half = spacing * 0.014;
    // Two lines each side of the middle: a hint of bays, not a grid.
    for (var i = -2; i < 2; i++) {
      final x = size.width / 2 + (i + 0.5) * spacing;
      canvas.drawPath(
        Path()
          ..moveTo(vanishing.dx, vanishing.dy)
          ..lineTo(x - half, size.height)
          ..lineTo(x + half, size.height)
          ..close(),
        line,
      );
    }
    canvas.restore();

    // The light strip along the edge of the parking floor.
    final light = Color.lerp(colors.primary, colors.onNavy, 0.35)!;
    final strip = Rect.fromLTRB(
      0,
      horizon - _stripHalfHeight,
      size.width,
      horizon + _stripHalfHeight,
    );
    final across = LinearGradient(
      colors: [
        light.withValues(alpha: 0),
        light,
        light,
        light.withValues(alpha: 0),
      ],
      stops: const [0, 0.3, 0.7, 1],
    ).createShader(strip);
    canvas
      ..drawRect(
        strip.inflate(_stripGlowSpread),
        Paint()
          ..shader = across
          ..maskFilter = const MaskFilter.blur(
            BlurStyle.normal,
            _stripGlowBlur,
          ),
      )
      ..drawRect(strip, Paint()..shader = across);
  }

  @override
  bool shouldRepaint(_ScenePainter oldDelegate) =>
      oldDelegate.colors != colors ||
      oldDelegate.skylineOnly != skylineOnly ||
      oldDelegate.cityHeight != cityHeight;
}
