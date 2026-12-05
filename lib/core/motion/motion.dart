import 'package:app/core/theme/app_dimensions.dart';
import 'package:flutter/material.dart';

/// Motion that explains a change of state: something arrived, was pressed,
/// was revealed or moved. All of it uses [AppMotion] durations, plays once
/// (never loops), and turns off when the device asks for reduced motion
/// (Settings > Accessibility > Remove animations on Android, Reduce Motion
/// on iOS): content then simply appears, and page changes become fades.
///
/// Rules: docs/design/tokens.md (Motion).
bool reduceMotion(BuildContext context) =>
    MediaQuery.maybeDisableAnimationsOf(context) ?? false;

/// Content that fades and rises into place once, the first time it is
/// built. In a list, [index] staggers the items a little (the first few
/// only, so a long list never waits).
class FadeSlideIn extends StatefulWidget {
  const FadeSlideIn({required this.child, this.index = 0, super.key});

  final Widget child;
  final int index;

  /// Items after this many start together.
  static const int maxStagger = 6;
  static const Duration step = AppMotion.stagger;

  @override
  State<FadeSlideIn> createState() => _FadeSlideInState();
}

class _FadeSlideInState extends State<FadeSlideIn>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _progress;

  @override
  void initState() {
    super.initState();
    // The stagger is part of the animation itself (an interval), not a
    // timer, so nothing is left pending when the widget goes away.
    final delay =
        FadeSlideIn.step * widget.index.clamp(0, FadeSlideIn.maxStagger);
    final total = delay + AppMotion.slow;
    _controller = AnimationController(vsync: this, duration: total);
    _progress = CurvedAnimation(
      parent: _controller,
      curve: Interval(
        delay.inMicroseconds / total.inMicroseconds,
        1,
        curve: AppMotion.enter,
      ),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) {
      _controller.value = 1;
    } else if (!_controller.isAnimating && _controller.value == 0) {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _progress,
    child: widget.child,
    builder: (context, child) => Opacity(
      opacity: _progress.value,
      child: Transform.translate(
        offset: Offset(0, (1 - _progress.value) * AppSpace.md),
        child: child,
      ),
    ),
  );
}

/// Something the user should notice appearing: a result, a code. Fades in
/// while growing from slightly smaller, once.
class Reveal extends StatelessWidget {
  const Reveal({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (reduceMotion(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: AppMotion.slow,
      curve: AppMotion.enter,
      child: child,
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.scale(
          scale:
              AppMotion.revealStartScale +
              (1 - AppMotion.revealStartScale) * value,
          child: child,
        ),
      ),
    );
  }
}

/// A press response for custom tappable surfaces (cards): a slight
/// shrink while the finger is down. Buttons get the same from
/// [AppMotion]-timed colour changes in their own styles.
class PressScale extends StatefulWidget {
  const PressScale({required this.child, this.enabled = true, super.key});

  final Widget child;
  final bool enabled;

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool _down = false;

  void _set(bool down) {
    if (_down != down) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled || reduceMotion(context)) return widget.child;
    return Listener(
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedScale(
        scale: _down ? AppMotion.pressedScale : 1,
        duration: AppMotion.fast,
        curve: AppMotion.enter,
        child: widget.child,
      ),
    );
  }
}

/// A figure that counts up from zero when it first shows, then holds. The
/// final text is what assistive technology reads; it never animates for
/// it, and with reduced motion the final text shows at once.
class CountUpText extends StatelessWidget {
  const CountUpText({
    required this.value,
    required this.format,
    this.style,
    super.key,
  });

  final double value;

  /// Turns a number (part-way or final) into its text.
  final String Function(double value) format;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final finalText = format(value);
    if (reduceMotion(context) || value == 0) {
      return Text(finalText, style: style);
    }
    return Semantics(
      label: finalText,
      excludeSemantics: true,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value),
        duration: AppMotion.countUp,
        curve: AppMotion.countUpCurve,
        builder: (context, shown, _) => Text(format(shown), style: style),
      ),
    );
  }
}

/// Page changes: the new page fades in while rising a little. With reduced
/// motion, a plain fade. Used for every platform except iOS, which keeps
/// its own swipe-back transition.
class AppPageTransitionsBuilder extends PageTransitionsBuilder {
  const AppPageTransitionsBuilder();

  @override
  Duration get transitionDuration => AppMotion.slow;

  @override
  Duration get reverseTransitionDuration => AppMotion.base;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final curved = CurvedAnimation(
      parent: animation,
      curve: AppMotion.enter,
      reverseCurve: AppMotion.exit,
    );
    if (reduceMotion(context)) {
      return FadeTransition(opacity: curved, child: child);
    }
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween(
          begin: const Offset(0, AppMotion.pageRise),
          end: Offset.zero,
        ).animate(curved),
        child: child,
      ),
    );
  }
}

/// How a part of a [BrandIntro] arrives.
enum IntroEffect {
  /// Fades in while growing from slightly smaller (the mark).
  reveal,

  /// Uncovered from left to right while fading in (the wordmark).
  wipe,

  /// Fades in while rising a little (text and buttons).
  rise,
}

/// The welcome screen's opening: one timeline of [AppMotion.brandIntro]
/// that its [IntroPart]s share, so the logo, the tagline and the ways in
/// arrive in order and never drift apart. It carries on from the system
/// launch screen, plays once, and with reduced motion everything is there
/// at once.
class BrandIntro extends StatefulWidget {
  const BrandIntro({required this.child, super.key});

  final Widget child;

  @override
  State<BrandIntro> createState() => _BrandIntroState();
}

class _BrandIntroState extends State<BrandIntro>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: AppMotion.brandIntro,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) {
      _controller.value = 1;
    } else if (!_controller.isAnimating && _controller.value == 0) {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _IntroTimeline(progress: _controller, child: widget.child);
}

class _IntroTimeline extends InheritedWidget {
  const _IntroTimeline({required this.progress, required super.child});

  final Animation<double> progress;

  @override
  bool updateShouldNotify(_IntroTimeline oldWidget) =>
      progress != oldWidget.progress;
}

/// A part of a [BrandIntro] that plays between [begin] and [end], as
/// shares of the timeline. Outside a [BrandIntro] it simply shows.
class IntroPart extends StatelessWidget {
  const IntroPart({
    required this.begin,
    required this.end,
    required this.effect,
    required this.child,
    super.key,
  }) : assert(0 <= begin && begin < end && end <= 1, 'begin < end, in 0..1');

  final double begin;
  final double end;
  final IntroEffect effect;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final timeline = context
        .dependOnInheritedWidgetOfExactType<_IntroTimeline>();
    if (timeline == null) return child;
    final interval = Interval(begin, end, curve: AppMotion.enter);
    return AnimatedBuilder(
      animation: timeline.progress,
      child: child,
      builder: (context, child) {
        final t = interval.transform(timeline.progress.value);
        // Nothing still hidden can be tapped.
        return IgnorePointer(
          ignoring: t == 0,
          child: Opacity(
            opacity: t,
            child: switch (effect) {
              IntroEffect.reveal => Transform.scale(
                scale:
                    AppMotion.revealStartScale +
                    (1 - AppMotion.revealStartScale) * t,
                child: child,
              ),
              IntroEffect.wipe => ClipRect(
                clipper: _WipeClipper(t),
                child: child,
              ),
              IntroEffect.rise => Transform.translate(
                offset: Offset(0, (1 - t) * AppSpace.md),
                child: child,
              ),
            },
          ),
        );
      },
    );
  }
}

class _WipeClipper extends CustomClipper<Rect> {
  const _WipeClipper(this.share);

  final double share;

  @override
  Rect getClip(Size size) =>
      Rect.fromLTWH(0, 0, size.width * share, size.height);

  @override
  bool shouldReclip(_WipeClipper oldClipper) => oldClipper.share != share;
}
