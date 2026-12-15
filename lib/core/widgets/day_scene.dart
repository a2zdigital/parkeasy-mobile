import 'package:app/core/theme/app_colors.dart';
import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/widgets/skyline.dart';
import 'package:flutter/material.dart';

/// The backdrop of a signed-in page's header: the city of the sign-in
/// steps, by day. Drawn in code from the colour tokens, like the night one.
/// It never moves and says nothing, so a screen reader skips it.
///
/// Everything in it is placed from its foot, so it looks the same whatever
/// the height of the status bar above it.
class DayScene extends StatelessWidget {
  const DayScene({
    this.showCity = true,
    this.showSun = true,
    this.lowSun = false,
    super.key,
  });

  /// False leaves the plain sky, for a bar with no room for the city.
  final bool showCity;

  /// The sun and clouds. False where text is over that part of the sky.
  final bool showSun;

  /// Sets the sun and clouds lower, behind the rooftops, where a short
  /// header's buttons are just above.
  final bool lowSun;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: RepaintBoundary(
      child: CustomPaint(
        painter: _DayPainter(
          context.colors,
          showCity: showCity,
          showSun: showSun,
          lowSun: lowSun,
        ),
        size: Size.infinite,
      ),
    ),
  );
}

class _DayPainter extends CustomPainter {
  const _DayPainter(
    this.colors, {
    required this.showCity,
    required this.showSun,
    required this.lowSun,
  });

  final AppColors colors;
  final bool showCity;
  final bool showSun;
  final bool lowSun;

  /// The clouds let a little sky through. Illustration value of this
  /// painting only.
  static const double _cloudOpacity = 0.8;

  /// [amount] of white mixed into the brand blue.
  Color _sky(double amount) =>
      Color.lerp(colors.primary, colors.onPrimary, amount)!;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final all = Offset.zero & size;
    canvas
      ..clipRect(all)
      ..drawRect(
        all,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [_sky(0.62), _sky(showCity ? 0.9 : 0.74)],
          ).createShader(all),
      );
    if (!showCity) return;

    if (showSun) _sun(canvas, size);

    final ground = size.height - AppSpace.sm;
    Skyline.paint(
      canvas,
      width: size.width,
      horizon: ground,
      tallest: AppSize.dayCity,
      block: Skyline.far,
      color: _sky(0.72),
    );
    Skyline.paint(
      canvas,
      width: size.width,
      horizon: ground,
      tallest: AppSize.dayCity * 0.62,
      block: Skyline.near,
      color: _sky(0.52),
      windows: _sky(0.8),
    );

    // The page itself is the ground: a low hill in its colour.
    canvas.drawPath(
      Path()
        ..moveTo(0, ground)
        ..quadraticBezierTo(
          size.width / 2,
          ground - AppSpace.lg,
          size.width,
          ground,
        )
        ..lineTo(size.width, size.height)
        ..lineTo(0, size.height)
        ..close(),
      Paint()..color = colors.canvas,
    );
  }

  void _sun(Canvas canvas, Size size) {
    final top = size.height - AppSize.dayCity;
    final drop = lowSun ? AppSpace.xl : 0.0;
    canvas.drawCircle(
      Offset(size.width * 0.82, top - AppSpace.lg + drop),
      AppSpace.xl,
      Paint()..color = colors.warning.container,
    );

    // Each cloud is a long pill with a shorter one on it.
    final cloud = Paint()
      ..color = colors.surface.withValues(alpha: _cloudOpacity);
    void drawCloud(double x, double y, double width) {
      RRect pill(double left, double top, double w, double h) =>
          RRect.fromLTRBR(left, top, left + w, top + h, Radius.circular(h / 2));
      canvas.drawPath(
        Path()
          ..addRRect(pill(x, y, width, AppSpace.md))
          ..addRRect(
            pill(x + width * 0.28, y - AppSpace.sm, width * 0.5, AppSpace.lg),
          ),
        cloud,
      );
    }

    drawCloud(size.width * 0.13, top - AppSpace.md + drop / 2, 56);
    drawCloud(size.width * 0.66, top - AppSpace.xxl + drop, 44);
  }

  @override
  bool shouldRepaint(_DayPainter oldDelegate) =>
      oldDelegate.colors != colors ||
      oldDelegate.showCity != showCity ||
      oldDelegate.showSun != showSun ||
      oldDelegate.lowSun != lowSun;
}
