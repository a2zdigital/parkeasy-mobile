import 'package:app/core/maps/location_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

/// The platform the directions open on.
enum DirectionsPlatform { android, ios, other }

/// The addresses to try, in order, to start turn-by-turn navigation to
/// [to]: the first one that opens wins. A pure function of its inputs.
///
///  - Android: Google Maps navigation, then the Google Maps web link.
///  - iOS: the Google Maps app, then Apple Maps, then the web link.
///  - Anything else: the web link.
///
/// Two-wheelers ask for Google's two-wheeler mode where it exists (the web
/// link and Android navigation); everywhere else it is driving.
List<Uri> directionsUris(
  MapPoint to, {
  required DirectionsPlatform platform,
  required bool twoWheeler,
}) {
  final at = '${to.latitude},${to.longitude}';
  final web = Uri.https('www.google.com', '/maps/dir/', {
    'api': '1',
    'destination': at,
    'travelmode': twoWheeler ? 'two-wheeler' : 'driving',
  });
  return switch (platform) {
    DirectionsPlatform.android => [
      Uri.parse('google.navigation:q=$at&mode=${twoWheeler ? 'l' : 'd'}'),
      web,
    ],
    DirectionsPlatform.ios => [
      Uri.parse('comgooglemaps://?daddr=$at&directionsmode=driving'),
      Uri.parse('http://maps.apple.com/?daddr=$at'),
      web,
    ],
    DirectionsPlatform.other => [web],
  };
}

/// Opens turn-by-turn navigation in a maps app outside this one.
/// `url_launcher` is used only behind this interface, so tests replace it.
abstract interface class DirectionsLauncher {
  /// Starts navigation to [to]. Returns false when nothing could open it.
  Future<bool> navigate(MapPoint to, {required bool twoWheeler});
}

final directionsLauncherProvider = Provider<DirectionsLauncher>(
  (ref) => const UrlLauncherDirections(),
);

class UrlLauncherDirections implements DirectionsLauncher {
  const UrlLauncherDirections();

  static DirectionsPlatform get _platform => kIsWeb
      ? DirectionsPlatform.other
      : switch (defaultTargetPlatform) {
          TargetPlatform.android => DirectionsPlatform.android,
          TargetPlatform.iOS => DirectionsPlatform.ios,
          _ => DirectionsPlatform.other,
        };

  @override
  Future<bool> navigate(MapPoint to, {required bool twoWheeler}) async {
    for (final uri in directionsUris(
      to,
      platform: _platform,
      twoWheeler: twoWheeler,
    )) {
      try {
        // An app link opens only if an app answers it (declared in the
        // Android queries and iOS LSApplicationQueriesSchemes); the web
        // link always has the browser.
        if (uri.scheme != 'https' && !await canLaunchUrl(uri)) continue;
        if (await launchUrl(uri, mode: LaunchMode.externalApplication)) {
          return true;
        }
      } on PlatformException {
        continue;
      }
    }
    return false;
  }
}
