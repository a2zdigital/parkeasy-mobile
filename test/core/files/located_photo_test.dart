import 'package:app/core/files/located_photo.dart';
import 'package:app/core/location/location_service.dart';
import 'package:app/core/time/iso_timestamp.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fakes.dart';

void main() {
  group('isoTimestampWithOffset', () {
    test('a UTC time carries +00:00', () {
      expect(
        isoTimestampWithOffset(DateTime.utc(2026, 12, 5, 9, 7, 3)),
        '2026-12-05T09:07:03+00:00',
      );
    });

    test('a local time carries its own offset', () {
      final local = DateTime(2026, 12, 15, 10, 30);
      final text = isoTimestampWithOffset(local);
      expect(text, startsWith('2026-12-15T10:30:00'));
      expect(text, matches(RegExp(r'[+-]\d{2}:\d{2}$')));
      // The same instant, read back.
      expect(DateTime.parse(text).toUtc(), local.toUtc());
    });
  });

  group('PhotoCapture', () {
    late FakeCameraService camera;
    late FakeLocationService location;
    final now = DateTime.utc(2026, 12, 15, 4, 30);

    PhotoCapture capture() =>
        PhotoCapture(camera: camera, location: location, clock: () => now);

    setUp(() {
      camera = FakeCameraService();
      location = FakeLocationService();
    });

    test('stamps the photo with the precise position and the time', () async {
      final photo = await capture().capture();

      expect(camera.taken, 1);
      expect(location.preciseAsked, 1);
      expect(photo!.fields(), {
        'latitude': '12.9352000',
        'longitude': '77.6245000',
        'captured_at': '2026-12-15T04:30:00+00:00',
        'accuracy_m': '8.0',
      });
      expect(photo.fields(prefix: 'photo_').keys, [
        'photo_latitude',
        'photo_longitude',
        'photo_captured_at',
        'photo_accuracy_m',
      ]);
    });

    test('backing out of the camera is null, and asks nothing else', () async {
      camera.next = null;

      expect(await capture().capture(), isNull);
      expect(location.preciseAsked, 0);
    });

    test('blocked location is found before the camera opens', () async {
      location.permission = LocationAccess.deniedForever;

      await expectLater(
        capture().capture(),
        throwsA(
          isA<CaptureException>()
              .having(
                (e) => e.problem,
                'problem',
                CaptureProblem.locationBlocked,
              )
              .having((e) => e.needsSettings, 'needsSettings', isTrue),
        ),
      );
      expect(camera.taken, 0);
    });

    for (final (failure, problem) in [
      (LocationFailure.denied, CaptureProblem.locationDenied),
      (LocationFailure.deniedForever, CaptureProblem.locationBlocked),
      (LocationFailure.serviceOff, CaptureProblem.locationOff),
      (LocationFailure.unavailable, CaptureProblem.locationUnavailable),
    ]) {
      test('a location failure is explained ($failure)', () async {
        location.failure = failure;

        await expectLater(
          capture().capture(),
          throwsA(
            isA<CaptureException>().having(
              (e) => e.problem,
              'problem',
              problem,
            ),
          ),
        );
      });
    }

    test('a camera problem passes through', () async {
      camera.problem = CaptureProblem.cameraUnavailable;

      await expectLater(
        capture().capture(),
        throwsA(
          isA<CaptureException>().having(
            (e) => e.problem,
            'problem',
            CaptureProblem.cameraUnavailable,
          ),
        ),
      );
    });
  });
}
