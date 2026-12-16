import 'package:app/core/maps/directions.dart';
import 'package:app/core/maps/geo.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const to = (latitude: 12.9756, longitude: 77.605);

  group('directionsUris', () {
    test('Android: Google navigation, then the web link, driving', () {
      final uris = directionsUris(
        to,
        platform: DirectionsPlatform.android,
        twoWheeler: false,
      );
      expect(uris.map((u) => u.toString()), [
        'google.navigation:q=12.9756,77.605&mode=d',
        'https://www.google.com/maps/dir/?api=1&destination=12.9756%2C77.605&travelmode=driving',
      ]);
    });

    test('Android two-wheeler asks for the two-wheeler mode', () {
      final uris = directionsUris(
        to,
        platform: DirectionsPlatform.android,
        twoWheeler: true,
      );
      expect(
        uris.first.toString(),
        'google.navigation:q=12.9756,77.605&mode=l',
      );
      expect(uris.last.queryParameters['travelmode'], 'two-wheeler');
    });

    test('iOS: Google Maps app, then Apple Maps, then the web link', () {
      final uris = directionsUris(
        to,
        platform: DirectionsPlatform.ios,
        twoWheeler: true,
      );
      expect(
        uris[0].toString(),
        'comgooglemaps://?daddr=12.9756,77.605&directionsmode=driving',
      );
      expect(uris[1].toString(), 'http://maps.apple.com/?daddr=12.9756,77.605');
      expect(uris[2].host, 'www.google.com');
      expect(uris[2].queryParameters['travelmode'], 'two-wheeler');
    });

    test('elsewhere: only the web link', () {
      final uris = directionsUris(
        to,
        platform: DirectionsPlatform.other,
        twoWheeler: false,
      );
      expect(uris, hasLength(1));
      expect(uris.single.queryParameters, {
        'api': '1',
        'destination': '12.9756,77.605',
        'travelmode': 'driving',
      });
    });
  });

  group('Geo', () {
    test('distance between two points about 1.1 km apart', () {
      final d = Geo.distanceMetres(
        (latitude: 12.0, longitude: 77.0),
        (latitude: 12.01, longitude: 77.0),
      );
      expect(d, closeTo(1112, 2));
    });

    test('arrival is within 100 m, inclusive', () {
      expect(Geo.hasArrived(0), isTrue);
      expect(Geo.hasArrived(100), isTrue);
      expect(Geo.hasArrived(100.1), isFalse);
    });

    test('ETA at 20 km/h for cars and 25 km/h for two-wheelers', () {
      expect(
        Geo.approxTravelTime(5000, twoWheeler: false),
        const Duration(minutes: 15),
      );
      expect(
        Geo.approxTravelTime(5000, twoWheeler: true),
        const Duration(minutes: 12),
      );
      // Rounded up, never zero.
      expect(
        Geo.approxTravelTime(10, twoWheeler: false),
        const Duration(minutes: 1),
      );
    });
  });
}
