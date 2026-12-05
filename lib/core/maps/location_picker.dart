import 'package:app/core/location/location_service.dart';
import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:app/core/widgets/state_views.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

/// A point on the map, in degrees.
typedef MapPoint = ({double latitude, double longitude});

/// Whether the Google Maps SDK has a key on this build. The key is a client
/// key injected at build time from untracked files
/// (docs/sop/google-maps-setup.md); without it the map is never opened, as
/// the SDK would stop the app.
final mapsAvailableProvider = FutureProvider<bool>((ref) async {
  if (kIsWeb ||
      (defaultTargetPlatform != TargetPlatform.android &&
          defaultTargetPlatform != TargetPlatform.iOS)) {
    return false;
  }
  try {
    return await const MethodChannel(
          'app/maps',
        ).invokeMethod<bool>('isConfigured') ??
        false;
  } on Object {
    return false;
  }
});

/// Draws the map. Behind an interface so tests draw a stand-in, as the real
/// map needs the platform.
abstract interface class MapView {
  /// A map centred on [center]. [onMoved] gets the new centre whenever the
  /// owner moves the map.
  Widget build({
    required MapPoint center,
    required double zoom,
    required ValueChanged<MapPoint> onMoved,
  });
}

final mapViewProvider = Provider<MapView>((ref) => const GoogleMapView());

class GoogleMapView implements MapView {
  const GoogleMapView();

  @override
  Widget build({
    required MapPoint center,
    required double zoom,
    required ValueChanged<MapPoint> onMoved,
  }) => GoogleMap(
    initialCameraPosition: CameraPosition(
      target: LatLng(center.latitude, center.longitude),
      zoom: zoom,
    ),
    rotateGesturesEnabled: false,
    tiltGesturesEnabled: false,
    myLocationButtonEnabled: false,
    mapToolbarEnabled: false,
    onCameraMove: (camera) => onMoved((
      latitude: camera.target.latitude,
      longitude: camera.target.longitude,
    )),
  );
}

/// Opens the "pin your facility's entrance" map at [start]. The pin stays in
/// the middle; the owner moves the map under it, or uses the phone's
/// location, and confirms. Returns the confirmed point, or null.
///
/// [startIsKnown] is true when [start] is the facility itself (a saved
/// pin); otherwise it is only the area, and the owner must move the map or
/// use their location before confirming.
Future<MapPoint?> pickLocationOnMap(
  BuildContext context, {
  required MapPoint start,
  required bool startIsKnown,
}) => Navigator.of(context).push(
  MaterialPageRoute<MapPoint>(
    builder: (_) =>
        LocationPickerScreen(start: start, startIsKnown: startIsKnown),
  ),
);

class LocationPickerScreen extends ConsumerStatefulWidget {
  const LocationPickerScreen({
    required this.start,
    required this.startIsKnown,
    super.key,
  });

  final MapPoint start;
  final bool startIsKnown;

  @override
  ConsumerState<LocationPickerScreen> createState() =>
      _LocationPickerScreenState();
}

class _LocationPickerScreenState extends ConsumerState<LocationPickerScreen> {
  late MapPoint _point = widget.start;
  late bool _placed = widget.startIsKnown;

  /// Changes when the map must be moved to a new point (the phone's
  /// location), so it opens there.
  int _jumps = 0;
  bool _locating = false;
  String? _error;

  Future<void> _usePhone() async {
    final l10n = context.l10n;
    setState(() {
      _locating = true;
      _error = null;
    });
    try {
      final position = await ref.read(locationServiceProvider).current();
      if (!mounted) return;
      setState(() {
        _locating = false;
        _point = (latitude: position.latitude, longitude: position.longitude);
        _placed = true;
        _jumps++;
      });
    } on LocationException catch (error) {
      if (!mounted) return;
      setState(() {
        _locating = false;
        _error = switch (error.failure) {
          LocationFailure.denied => l10n.facilityLocationDenied,
          LocationFailure.deniedForever => l10n.facilityLocationDeniedForever,
          LocationFailure.serviceOff => l10n.facilityLocationServiceOff,
          LocationFailure.unavailable => l10n.facilityLocationPhoneFailed,
        };
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = context.text;
    final colors = context.colors;
    final available = ref.watch(mapsAvailableProvider);
    final at =
        '${_point.latitude.toStringAsFixed(6)}, ${_point.longitude.toStringAsFixed(6)}';

    final Widget map = switch (available) {
      AsyncData(value: true) => Stack(
        fit: StackFit.expand,
        children: [
          KeyedSubtree(
            key: ValueKey(_jumps),
            child: ref
                .watch(mapViewProvider)
                .build(
                  center: _point,
                  zoom: widget.startIsKnown || _jumps > 0 ? 18 : 15,
                  onMoved: (point) => setState(() {
                    _point = point;
                    _placed = true;
                  }),
                ),
          ),
          // The pin stays in the middle; its tip marks the spot.
          IgnorePointer(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.only(bottom: AppSize.mapPin),
                child: Semantics(
                  label: l10n.mapPickerPin,
                  child: Icon(
                    Icons.location_pin,
                    size: AppSize.mapPin,
                    color: colors.danger.solid,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      AsyncData() => EmptyState(
        icon: Icons.map_outlined,
        title: l10n.mapUnavailableTitle,
        body: l10n.mapUnavailableBody,
      ),
      _ => const Center(child: CircularProgressIndicator()),
    };

    return Scaffold(
      appBar: AppBar(title: Text(l10n.mapPickerTitle)),
      body: Column(
        children: [
          Expanded(child: map),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(AppSpace.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    _placed ? l10n.mapPickerHint : l10n.mapPickerHintNoStart,
                    style: text.bodySmall.copyWith(color: colors.textSecondary),
                  ),
                  if (_placed) ...[
                    const Gap.xs(),
                    Text(l10n.mapPickerAt(at), style: text.body),
                  ],
                  if (_error != null) ...[
                    const Gap.xs(),
                    Text(
                      _error!,
                      style: text.bodySmall.copyWith(
                        color: colors.danger.solid,
                      ),
                    ),
                  ],
                  const Gap.md(),
                  SecondaryButton(
                    label: l10n.facilityLocationUsePhone,
                    onPressed: _locating ? null : _usePhone,
                  ),
                  const Gap.sm(),
                  PrimaryButton(
                    label: l10n.mapPickerConfirm,
                    onPressed: _placed && !_locating
                        ? () => Navigator.of(context).pop(_point)
                        : null,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
