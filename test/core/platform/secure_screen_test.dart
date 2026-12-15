import 'package:app/core/config/app_config.dart';
import 'package:app/core/platform/secure_screen.dart';
import 'package:app/core/providers.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('app/secure_screen');
  late List<String> calls;

  setUp(() {
    calls = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call.method);
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );
  });

  test('protects the screen until the last request is released', () async {
    final screen = PlatformSecureScreen(isAndroid: true);

    await screen.acquire();
    await screen.acquire();
    await screen.release();
    expect(calls, ['enable']);

    await screen.release();
    expect(calls, ['enable', 'disable']);

    // A release with nothing held does nothing.
    await screen.release();
    expect(calls, ['enable', 'disable']);
  });

  test('does nothing on other platforms', () async {
    final screen = PlatformSecureScreen(isAndroid: false);

    await screen.acquire();
    await screen.release();

    expect(calls, isEmpty);
  });

  test('a platform failure never reaches the screen', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          channel,
          (call) async => throw PlatformException(code: 'no-window'),
        );
    final screen = PlatformSecureScreen(isAndroid: true);

    await expectLater(screen.acquire(), completes);
    await expectLater(screen.release(), completes);
  });

  test('a build without the channel is tolerated', () async {
    final screen = PlatformSecureScreen(
      channel: const MethodChannel('app/missing'),
      isAndroid: true,
    );

    await expectLater(screen.acquire(), completes);
  });

  test('ALLOW_SCREENSHOTS turns the protection off everywhere', () {
    AppConfig make({required bool allow}) => AppConfig.validated(
      apiBaseUrl: 'http://10.0.2.2:8000',
      environment: 'local',
      searchLatitude: '12.9716',
      searchLongitude: '77.5946',
      searchLabel: 'Bengaluru',
      searchRadiusKm: '25',
      allowScreenshots: allow,
      releaseMode: false,
    );
    for (final (allow, type) in [
      (true, UnprotectedScreen),
      (false, PlatformSecureScreen),
    ]) {
      final container = ProviderContainer(
        overrides: [appConfigProvider.overrideWithValue(make(allow: allow))],
      );
      addTearDown(container.dispose);
      expect(container.read(secureScreenProvider).runtimeType, type);
    }
  });
}
