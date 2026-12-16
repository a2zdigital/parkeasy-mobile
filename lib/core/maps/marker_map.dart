import 'dart:async';
import 'dart:ui' as ui;

import 'package:app/core/maps/location_picker.dart';
import 'package:app/core/theme/app_colors.dart';
import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

/// The part of the map on screen, in degrees.
typedef MapBox = ({double north, double south, double east, double west});

/// One labelled pin: [label] is drawn on it (a price), in the colours of
/// [tone]. [semanticLabel] says the same for a screen reader.
class MapPin {
  const MapPin({
    required this.id,
    required this.point,
    required this.label,
    required this.tone,
    required this.semanticLabel,
  });

  final String id;
  final MapPoint point;
  final String label;
  final StatusTone tone;
  final String semanticLabel;
}

/// Draws a map with labelled pins. Behind an interface so tests draw a
/// stand-in, as the real map needs the platform.
abstract interface class MarkerMapView {
  /// A map that opens on [center] and moves there whenever [center]
  /// changes. [onIdle] gets the visible box each time the map stops
  /// moving; [onPinTap] the id of a tapped pin; [onMapTap] a tap elsewhere.
  Widget build({
    required MapPoint center,
    required double zoom,
    required List<MapPin> pins,
    required String? selectedId,
    required ValueChanged<MapBox> onIdle,
    required ValueChanged<String> onPinTap,
    required VoidCallback onMapTap,
    double bottomPadding = 0,
  });
}

final markerMapViewProvider = Provider<MarkerMapView>(
  (ref) => const GoogleMarkerMapView(),
);

class GoogleMarkerMapView implements MarkerMapView {
  const GoogleMarkerMapView();

  @override
  Widget build({
    required MapPoint center,
    required double zoom,
    required List<MapPin> pins,
    required String? selectedId,
    required ValueChanged<MapBox> onIdle,
    required ValueChanged<String> onPinTap,
    required VoidCallback onMapTap,
    double bottomPadding = 0,
  }) => _GoogleMarkerMap(
    center: center,
    zoom: zoom,
    pins: pins,
    selectedId: selectedId,
    onIdle: onIdle,
    onPinTap: onPinTap,
    onMapTap: onMapTap,
    bottomPadding: bottomPadding,
  );
}

class _GoogleMarkerMap extends StatefulWidget {
  const _GoogleMarkerMap({
    required this.center,
    required this.zoom,
    required this.pins,
    required this.selectedId,
    required this.onIdle,
    required this.onPinTap,
    required this.onMapTap,
    this.bottomPadding = 0,
  });

  /// Keeps the map's own controls and logo clear of what covers its bottom.
  final double bottomPadding;
  final MapPoint center;
  final double zoom;
  final List<MapPin> pins;
  final String? selectedId;
  final ValueChanged<MapBox> onIdle;
  final ValueChanged<String> onPinTap;
  final VoidCallback onMapTap;

  @override
  State<_GoogleMarkerMap> createState() => _GoogleMarkerMapState();
}

class _GoogleMarkerMapState extends State<_GoogleMarkerMap> {
  GoogleMapController? _controller;

  /// Drawn pins, by what they show; a pin is drawn once per look.
  final Map<String, BitmapDescriptor> _icons = {};
  Set<Marker> _markers = const {};
  int _drawing = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _draw();
  }

  @override
  void didUpdateWidget(_GoogleMarkerMap old) {
    super.didUpdateWidget(old);
    if (old.center != widget.center) {
      _controller?.animateCamera(
        CameraUpdate.newLatLng(
          LatLng(widget.center.latitude, widget.center.longitude),
        ),
      );
    }
    if (old.pins != widget.pins || old.selectedId != widget.selectedId) {
      _draw();
    }
  }

  Future<void> _draw() async {
    final drawing = ++_drawing;
    final colors = context.colors;
    final ratio = MediaQuery.devicePixelRatioOf(context);
    final markers = <Marker>{};
    for (final pin in widget.pins) {
      final selected = pin.id == widget.selectedId;
      final key = '${pin.label}|${pin.tone.name}|$selected|$ratio';
      final icon = _icons[key] ??= await _pinIcon(
        pin.label,
        colors.tone(pin.tone),
        selected: selected,
        selectedBorder: colors.textPrimary,
        ratio: ratio,
      );
      markers.add(
        Marker(
          markerId: MarkerId(pin.id),
          position: LatLng(pin.point.latitude, pin.point.longitude),
          icon: icon,
          anchor: const Offset(0.5, 0.5),
          zIndexInt: selected ? 1 : 0,
          consumeTapEvents: true,
          onTap: () => widget.onPinTap(pin.id),
        ),
      );
    }
    if (!mounted || drawing != _drawing) return;
    setState(() => _markers = markers);
  }

  Future<void> _idle() async {
    final controller = _controller;
    if (controller == null) return;
    final region = await controller.getVisibleRegion();
    if (!mounted) return;
    widget.onIdle((
      north: region.northeast.latitude,
      south: region.southwest.latitude,
      east: region.northeast.longitude,
      west: region.southwest.longitude,
    ));
  }

  @override
  Widget build(BuildContext context) => GoogleMap(
    initialCameraPosition: CameraPosition(
      target: LatLng(widget.center.latitude, widget.center.longitude),
      zoom: widget.zoom,
    ),
    markers: _markers,
    padding: EdgeInsets.only(bottom: widget.bottomPadding),
    rotateGesturesEnabled: false,
    tiltGesturesEnabled: false,
    myLocationButtonEnabled: false,
    mapToolbarEnabled: false,
    zoomControlsEnabled: false,
    onMapCreated: (controller) {
      _controller = controller;
      _idle();
    },
    onCameraIdle: _idle,
    onTap: (_) => widget.onMapTap(),
  );
}

/// A rounded label, in a tone's container and text colours (a checked
/// contrast pair), with the tone's solid colour as its border.
Future<BitmapDescriptor> _pinIcon(
  String label,
  ToneColors tone, {
  required bool selected,
  required Color selectedBorder,
  required double ratio,
}) async {
  final painter = TextPainter(
    text: TextSpan(
      text: label,
      style: TextStyle(
        fontFamily: 'Inter',
        fontSize: AppSize.mapMarkerText * ratio,
        fontWeight: FontWeight.w700,
        color: tone.strong,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  final height = AppSize.mapMarkerHeight * ratio;
  final width = painter.width + AppSpace.md * 2 * ratio;
  final border = (selected ? AppSize.focusBorderWidth * 1.5 : 1.5) * ratio;

  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final shape = RRect.fromRectAndRadius(
    Rect.fromLTWH(0, 0, width, height).deflate(border / 2),
    Radius.circular(height / 2),
  );
  canvas
    ..drawRRect(shape, Paint()..color = tone.container)
    ..drawRRect(
      shape,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = border
        ..color = selected ? selectedBorder : tone.solid,
    );
  painter.paint(
    canvas,
    Offset((width - painter.width) / 2, (height - painter.height) / 2),
  );
  final image = await recorder.endRecording().toImage(
    width.ceil(),
    height.ceil(),
  );
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  return BitmapDescriptor.bytes(
    bytes!.buffer.asUint8List(),
    imagePixelRatio: ratio,
  );
}
