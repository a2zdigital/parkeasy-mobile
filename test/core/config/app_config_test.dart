import 'dart:convert';
import 'dart:io';

import 'package:app/core/config/app_config.dart';
import 'package:flutter_test/flutter_test.dart';

AppConfig config({
  String apiBaseUrl = 'http://10.0.2.2:8000/',
  String environment = 'local',
  bool enablePaymentSimulation = false,
  String latitude = '12.9716',
  String longitude = '77.5946',
  String label = 'Bengaluru',
  String radius = '25',
  bool releaseMode = false,
}) => AppConfig.validated(
  apiBaseUrl: apiBaseUrl,
  environment: environment,
  enablePaymentSimulation: enablePaymentSimulation,
  searchLatitude: latitude,
  searchLongitude: longitude,
  searchLabel: label,
  searchRadiusKm: radius,
  releaseMode: releaseMode,
);

/// Validates an environment file the way the app reads it.
AppConfig fromFile(String path, {required bool releaseMode}) {
  final values =
      jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;
  return AppConfig.validated(
    apiBaseUrl: values['API_BASE_URL'] as String,
    environment: values['ENVIRONMENT'] as String,
    enablePaymentSimulation: values['ENABLE_PAYMENT_SIMULATION'] as bool,
    searchLatitude: values['DEFAULT_SEARCH_LAT'] as String,
    searchLongitude: values['DEFAULT_SEARCH_LNG'] as String,
    searchLabel: values['DEFAULT_SEARCH_LABEL'] as String,
    searchRadiusKm: values['DEFAULT_SEARCH_RADIUS_KM'] as String,
    allowScreenshots: values['ALLOW_SCREENSHOTS'] as bool? ?? false,
    releaseMode: releaseMode,
  );
}

void main() {
  test('builds the versioned API base and trims a trailing slash', () {
    final local = config();

    expect(local.apiV1, 'http://10.0.2.2:8000/api/v1');
    expect(local.environment, AppEnvironment.local);
    expect(local.enablePaymentSimulation, isFalse);
  });

  test('refuses to start when no environment file was passed', () {
    expect(
      () => config(apiBaseUrl: '', environment: ''),
      throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'message',
          contains('--dart-define-from-file'),
        ),
      ),
    );
    expect(AppConfig.fromEnvironment, throwsStateError);
  });

  test('refuses an unknown environment name or a value that is not a URL', () {
    expect(
      () => config(apiBaseUrl: 'http://x.test', environment: 'qa'),
      throwsStateError,
    );
    expect(() => config(apiBaseUrl: 'localhost'), throwsStateError);
  });

  test('requires https outside local', () {
    for (final environment in ['staging', 'production']) {
      expect(
        () => config(
          apiBaseUrl: 'http://api.example.test',
          environment: environment,
        ),
        throwsStateError,
        reason: environment,
      );
    }
    expect(
      config(
        apiBaseUrl: 'https://api.example.test',
        environment: 'staging',
      ).environment,
      AppEnvironment.staging,
    );
  });

  test('payment simulation can never be on in production', () {
    expect(
      () => config(
        apiBaseUrl: 'https://api.example.test',
        environment: 'production',
        enablePaymentSimulation: true,
      ),
      throwsStateError,
    );
  });

  test('carries the search origin and radius', () {
    final local = config();

    expect(local.searchOrigin.latitude, 12.9716);
    expect(local.searchOrigin.label, 'Bengaluru');
    expect(local.searchRadiusKm, 25);
  });

  test(
    'refuses a search origin that is not a real place, or a radius the API rejects',
    () {
      expect(() => config(latitude: '120'), throwsStateError);
      expect(() => config(longitude: 'east'), throwsStateError);
      expect(() => config(label: ''), throwsStateError);
      expect(() => config(radius: '80'), throwsStateError);
      expect(() => config(radius: '0'), throwsStateError);
    },
  );

  group('a release build', () {
    test('refuses the local environment', () {
      expect(
        () => config(apiBaseUrl: 'https://api.example.test', releaseMode: true),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('ENVIRONMENT=local'),
          ),
        ),
      );
    });

    test('refuses an address that is not https', () {
      expect(() => config(releaseMode: true), throwsStateError);
      for (final environment in ['staging', 'production']) {
        expect(
          () => config(
            apiBaseUrl: 'http://api.example.test',
            environment: environment,
            releaseMode: true,
          ),
          throwsStateError,
          reason: environment,
        );
      }
    });

    test('refuses payment simulation, on staging too', () {
      expect(
        () => config(
          apiBaseUrl: 'https://api.staging.example.test',
          environment: 'staging',
          enablePaymentSimulation: true,
          releaseMode: true,
        ),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('payment simulation'),
          ),
        ),
      );
    });

    test('accepts staging and production over https without simulation', () {
      for (final environment in ['staging', 'production']) {
        expect(
          config(
            apiBaseUrl: 'https://api.example.test',
            environment: environment,
            releaseMode: true,
          ).environment.name,
          environment,
        );
      }
    });

    test('a debug build still allows staging with simulation', () {
      expect(
        config(
          apiBaseUrl: 'https://api.staging.example.test',
          environment: 'staging',
          enablePaymentSimulation: true,
        ).enablePaymentSimulation,
        isTrue,
      );
    });
  });

  group('the example environment files', () {
    test('local is valid for a debug build only', () {
      expect(
        fromFile('env/local.example.json', releaseMode: false).environment,
        AppEnvironment.local,
      );
      expect(
        () => fromFile('env/local.example.json', releaseMode: true),
        throwsStateError,
      );
    });

    test('staging is valid for a release build', () {
      final staging = fromFile('env/staging.example.json', releaseMode: true);

      expect(staging.environment, AppEnvironment.staging);
      expect(staging.apiBaseUrl, startsWith('https://'));
      expect(staging.enablePaymentSimulation, isFalse);
    });

    test('staging has the same keys as local', () {
      Set<String> keys(String path) =>
          (jsonDecode(File(path).readAsStringSync()) as Map).keys
              .cast<String>()
              .toSet();

      expect(keys('env/staging.example.json'), keys('env/local.example.json'));
    });
  });

  test('screenshots are protected unless an internal build allows them', () {
    expect(config().allowScreenshots, isFalse);
    expect(
      fromFile('env/local.example.json', releaseMode: false).allowScreenshots,
      isTrue,
    );
    expect(
      () => AppConfig.validated(
        apiBaseUrl: 'https://api.example.com',
        environment: 'production',
        searchLatitude: '12.9716',
        searchLongitude: '77.5946',
        searchLabel: 'Bengaluru',
        searchRadiusKm: '25',
        allowScreenshots: true,
        releaseMode: true,
      ),
      throwsStateError,
    );
  });
}
