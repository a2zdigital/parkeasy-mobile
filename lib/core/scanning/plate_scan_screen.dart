import 'dart:async';

import 'package:app/core/scanning/plate_frame_source.dart';
import 'package:app/core/scanning/plate_reader.dart';
import 'package:app/core/theme/app_colors.dart';
import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum _Phase { starting, scanning, found, denied, unavailable }

/// The camera, full screen, reading a number plate inside a plate-shaped
/// guide. Pops with the plate number once the person chooses "Use this",
/// or with null ("Type it instead", back, or no camera).
class PlateScanScreen extends ConsumerStatefulWidget {
  const PlateScanScreen({super.key});

  /// How long the camera reads without finding a plate before the tips.
  static const tipsAfter = Duration(seconds: 10);

  @override
  ConsumerState<PlateScanScreen> createState() => _PlateScanScreenState();
}

class _PlateScanScreenState extends ConsumerState<PlateScanScreen>
    with WidgetsBindingObserver {
  late final PlateFrameSource _source;
  final _stabilizer = PlateStabilizer();
  StreamSubscription<String>? _frames;
  Timer? _tipsTimer;
  // Camera calls run one after another, never overlapping.
  Future<void> _camera = Future.value();
  bool _open = false;
  bool _disposed = false;

  _Phase _phase = _Phase.starting;
  String? _plate;
  bool _torch = false;
  bool _showTips = false;

  @override
  void initState() {
    super.initState();
    _source = ref.read(plateFrameSourceProvider)();
    _frames = _source.frames.listen(_onFrame);
    WidgetsBinding.instance.addObserver(this);
    _run(_start);
  }

  @override
  void dispose() {
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    _tipsTimer?.cancel();
    unawaited(_frames?.cancel());
    // The source stops its image stream before it releases the camera.
    _run(_source.dispose);
    super.dispose();
  }

  void _run(Future<void> Function() step) {
    _camera = _camera.then((_) => step()).catchError((Object _) {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
        if (_open) {
          _open = false;
          _torch = false;
          _tipsTimer?.cancel();
          _run(_source.stop);
        }
      case AppLifecycleState.resumed:
        // Also retries after the person allowed the camera in settings.
        if (!_open) _run(_start);
      case AppLifecycleState.detached:
        break;
    }
  }

  Future<void> _start() async {
    if (_disposed) return;
    try {
      await _source.start();
    } on PlateCameraException catch (error) {
      if (!mounted) return;
      setState(
        () => _phase = error.failure == PlateCameraFailure.denied
            ? _Phase.denied
            : _Phase.unavailable,
      );
      return;
    }
    if (_disposed) return;
    _open = true;
    if (_phase == _Phase.found) {
      await _source.freeze();
    } else {
      _stabilizer.reset();
      _restartTips();
      if (mounted) setState(() => _phase = _Phase.scanning);
    }
  }

  void _restartTips() {
    _tipsTimer?.cancel();
    _showTips = false;
    _tipsTimer = Timer(PlateScanScreen.tipsAfter, () {
      if (mounted && _phase == _Phase.scanning) {
        setState(() => _showTips = true);
      }
    });
  }

  void _onFrame(String text) {
    if (_phase != _Phase.scanning) return;
    final plate = _stabilizer.add(PlateNumbers.candidates(text));
    if (plate == null) return;
    _tipsTimer?.cancel();
    unawaited(HapticFeedback.mediumImpact());
    _run(_source.freeze);
    setState(() {
      _phase = _Phase.found;
      _plate = plate;
      _showTips = false;
    });
  }

  void _scanAgain() {
    _stabilizer.reset();
    _restartTips();
    _run(_source.resume);
    setState(() {
      _phase = _Phase.scanning;
      _plate = null;
    });
  }

  Future<void> _toggleTorch() async {
    final on = await _source.setTorch(on: !_torch);
    if (mounted) setState(() => _torch = on);
  }

  void _typeInstead() => Navigator.of(context).pop();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final camera = _phase == _Phase.scanning || _phase == _Phase.found;

    return Scaffold(
      backgroundColor: camera ? colors.cameraScrim : colors.surface,
      extendBodyBehindAppBar: camera,
      appBar: AppBar(
        title: Text(l10n.plateScanTitle),
        backgroundColor: camera ? colors.cameraScrim : null,
        foregroundColor: camera ? colors.onCamera : null,
        actions: [
          if (_phase == _Phase.scanning)
            IconButton(
              key: const ValueKey('plate-scan-torch'),
              tooltip: _torch ? l10n.plateScanTorchOff : l10n.plateScanTorchOn,
              icon: Icon(_torch ? Icons.flash_off : Icons.flash_on),
              onPressed: _toggleTorch,
            ),
        ],
      ),
      body: switch (_phase) {
        _Phase.starting => const Center(child: CircularProgressIndicator()),
        _Phase.denied => _CameraProblem(
          message: l10n.plateScanCameraDenied,
          onOpenSettings: () => unawaited(_source.openSettings()),
          onTypeInstead: _typeInstead,
        ),
        _Phase.unavailable => _CameraProblem(
          message: l10n.plateScanUnavailable,
          onTypeInstead: _typeInstead,
        ),
        _Phase.scanning || _Phase.found => _viewfinder(context),
      },
    );
  }

  Widget _viewfinder(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final plate = _plate;
    final found = _phase == _Phase.found && plate != null;
    final cameraText = context.text.body.copyWith(color: colors.onCamera);

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth * AppSize.plateGuideWidthFactor;
        final guide = Rect.fromCenter(
          center: constraints.biggest.center(Offset.zero),
          width: width,
          height: width / AppSize.plateGuideAspect,
        );
        return Stack(
          fit: StackFit.expand,
          children: [
            _source.buildPreview(context),
            CustomPaint(
              painter: _GuidePainter(
                guide: guide,
                scrim: colors.cameraScrim,
                border: found
                    ? colors.tone(StatusTone.success).solid
                    : colors.onCamera,
              ),
            ),
            Positioned(
              left: AppSpace.lg,
              right: AppSpace.lg,
              bottom: constraints.maxHeight - guide.top + AppSpace.lg,
              child: Text(
                l10n.plateScanHint,
                textAlign: TextAlign.center,
                style: cameraText,
              ),
            ),
            if (_showTips)
              Positioned(
                left: AppSpace.xl,
                right: AppSpace.xl,
                top: guide.bottom + AppSpace.lg,
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    l10n.plateScanTips,
                    textAlign: TextAlign.center,
                    style: cameraText,
                  ),
                ),
              ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.all(AppSpace.lg),
                  child: found
                      ? _ConfirmBar(
                          plate: plate,
                          onUse: () => Navigator.of(context).pop(plate),
                          onScanAgain: _scanAgain,
                        )
                      : SecondaryButton(
                          label: l10n.plateScanTypeInstead,
                          onNavy: true,
                          onPressed: _typeInstead,
                        ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Dims everything but the guide and draws the guide's outline.
class _GuidePainter extends CustomPainter {
  const _GuidePainter({
    required this.guide,
    required this.scrim,
    required this.border,
  });

  final Rect guide;
  final Color scrim;
  final Color border;

  @override
  void paint(Canvas canvas, Size size) {
    final hole = RRect.fromRectAndRadius(
      guide,
      const Radius.circular(AppRadius.control),
    );
    canvas
      ..drawPath(
        Path.combine(
          PathOperation.difference,
          Path()..addRect(Offset.zero & size),
          Path()..addRRect(hole),
        ),
        Paint()..color = scrim,
      )
      ..drawRRect(
        hole,
        Paint()
          ..color = border
          ..style = PaintingStyle.stroke
          ..strokeWidth = AppSize.focusBorderWidth,
      );
  }

  @override
  bool shouldRepaint(_GuidePainter old) =>
      old.guide != guide || old.scrim != scrim || old.border != border;
}

class _ConfirmBar extends StatelessWidget {
  const _ConfirmBar({
    required this.plate,
    required this.onUse,
    required this.onScanAgain,
  });

  final String plate;
  final VoidCallback onUse;
  final VoidCallback onScanAgain;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final shown = PlateNumbers.display(plate);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: AppRadius.cardAll,
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              liveRegion: true,
              label: l10n.plateScanFound(shown),
              child: ExcludeSemantics(
                child: Text(
                  shown,
                  key: const ValueKey('plate-scan-result'),
                  textAlign: TextAlign.center,
                  style: context.text.h2,
                ),
              ),
            ),
            const Gap.md(),
            PrimaryButton(label: l10n.plateScanUse, onPressed: onUse),
            const Gap.sm(),
            SecondaryButton(label: l10n.plateScanAgain, onPressed: onScanAgain),
          ],
        ),
      ),
    );
  }
}

class _CameraProblem extends StatelessWidget {
  const _CameraProblem({
    required this.message,
    required this.onTypeInstead,
    this.onOpenSettings,
  });

  final String message;
  final VoidCallback onTypeInstead;
  final VoidCallback? onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final onOpenSettings = this.onOpenSettings;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.xl),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              message,
              textAlign: TextAlign.center,
              style: context.text.body,
            ),
            const Gap.lg(),
            if (onOpenSettings != null) ...[
              PrimaryButton(
                label: l10n.plateScanOpenSettings,
                onPressed: onOpenSettings,
              ),
              const Gap.sm(),
            ],
            SecondaryButton(
              label: l10n.plateScanTypeInstead,
              onPressed: onTypeInstead,
            ),
          ],
        ),
      ),
    );
  }
}
