import 'package:app/core/maps/location_picker.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

/// A place on the "Get there" map: the facility or one of its gates.
class RoutePlace {
  const RoutePlace({
    required this.id,
    required this.point,
    required this.title,
    this.isDestination = false,
  });

  final String id;
  final MapPoint point;
  final String title;

  /// The place the dashed line and the navigation go to.
  final bool isDestination;
}

/// Draws the way to a facility: the places, the phone's position as a dot
/// when known, and a dashed straight line between it and the destination
/// (never a road route). Behind an interface so tests draw a stand-in, as
/// the real map needs the platform.
abstract interface class RouteMapView {
  Widget build({
    required List<RoutePlace> places,
    required MapPoint destination,
    required MapPoint? me,
  });
}

final routeMapViewProvider = Provider<RouteMapView>(
  (ref) => const GoogleRouteMapView(),
);

class GoogleRouteMapView implements RouteMapView {
  const GoogleRouteMapView();

  @override
  Widget build({
    required List<RoutePlace> places,
    required MapPoint destination,
    required MapPoint? me,
  }) => _GoogleRouteMap(places: places, destination: destination, me: me);
}

class _GoogleRouteMap extends StatefulWidget {
  const _GoogleRouteMap({
    required this.places,
    required this.destination,
    required this.me,
  });

  final List<RoutePlace> places;
  final MapPoint destination;
  final MapPoint? me;

  @override
  State<_GoogleRouteMap> createState() => _GoogleRouteMapState();
}

class _GoogleRouteMapState extends State<_GoogleRouteMap> {
  static const double _zoom = 16;
  static const double _fitPadding = 64;
  static const double _dotRadiusMetres = 8;
  static const int _lineWidth = 4;
  static const double _dash = 16;
  static const double _gap = 10;

  GoogleMapController? _controller;

  static LatLng _at(MapPoint point) => LatLng(point.latitude, point.longitude);

  @override
  void didUpdateWidget(_GoogleRouteMap old) {
    super.didUpdateWidget(old);
    if (old.me != widget.me) _follow();
  }

  /// Keeps both the phone and the destination on screen as the phone
  /// moves.
  void _follow() {
    final controller = _controller;
    final me = widget.me;
    if (controller == null) return;
    if (me == null) {
      controller.animateCamera(
        CameraUpdate.newLatLngZoom(_at(widget.destination), _zoom),
      );
      return;
    }
    final a = widget.destination;
    controller.animateCamera(
      CameraUpdate.newLatLngBounds(
        LatLngBounds(
          southwest: LatLng(
            a.latitude < me.latitude ? a.latitude : me.latitude,
            a.longitude < me.longitude ? a.longitude : me.longitude,
          ),
          northeast: LatLng(
            a.latitude > me.latitude ? a.latitude : me.latitude,
            a.longitude > me.longitude ? a.longitude : me.longitude,
          ),
        ),
        _fitPadding,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final me = widget.me;
    return GoogleMap(
      initialCameraPosition: CameraPosition(
        target: _at(widget.destination),
        zoom: _zoom,
      ),
      markers: {
        for (final place in widget.places)
          Marker(
            markerId: MarkerId(place.id),
            position: _at(place.point),
            infoWindow: InfoWindow(title: place.title),
            icon: BitmapDescriptor.defaultMarkerWithHue(
              place.isDestination
                  ? BitmapDescriptor.hueRed
                  : BitmapDescriptor.hueAzure,
            ),
          ),
      },
      // The phone's position, drawn from the app's own location stream.
      circles: {
        if (me != null)
          Circle(
            circleId: const CircleId('me'),
            center: _at(me),
            radius: _dotRadiusMetres,
            fillColor: colors.primary,
            strokeColor: colors.surface,
            strokeWidth: 3,
          ),
      },
      polylines: {
        if (me != null)
          Polyline(
            polylineId: const PolylineId('line'),
            points: [_at(me), _at(widget.destination)],
            color: colors.primary,
            width: _lineWidth,
            patterns: [PatternItem.dash(_dash), PatternItem.gap(_gap)],
          ),
      },
      rotateGesturesEnabled: false,
      tiltGesturesEnabled: false,
      myLocationButtonEnabled: false,
      mapToolbarEnabled: false,
      zoomControlsEnabled: false,
      onMapCreated: (controller) {
        _controller = controller;
        _follow();
      },
    );
  }
}
