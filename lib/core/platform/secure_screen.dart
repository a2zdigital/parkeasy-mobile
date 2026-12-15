import 'package:app/core/providers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Keeps what is on screen out of screenshots, screen recordings and the
/// recent-apps preview while identity documents (Aadhaar, PAN) are shown.
///
/// Requests are counted: a sheet opened over a protected section asks
/// again, and the protection ends only when the last one is released. Use
/// it through `SecureArea` (`lib/core/widgets/secure_area.dart`).
abstract interface class SecureScreen {
  /// Starts protecting the screen, or keeps it protected.
  Future<void> acquire();

  /// Ends one [acquire]. The protection ends with the last one.
  Future<void> release();
}

final secureScreenProvider = Provider<SecureScreen>(
  (ref) => ref.watch(appConfigProvider).allowScreenshots
      ? const UnprotectedScreen()
      : PlatformSecureScreen(),
);

/// For internal test builds with `ALLOW_SCREENSHOTS`: protects nothing, so
/// testers can capture every screen. Never used in production.
class UnprotectedScreen implements SecureScreen {
  const UnprotectedScreen();

  @override
  Future<void> acquire() async {}

  @override
  Future<void> release() async {}
}

/// Android: `FLAG_SECURE` on the window, set by `MainActivity`. Other
/// platforms have no equivalent, so it does nothing there.
class PlatformSecureScreen implements SecureScreen {
  PlatformSecureScreen({
    MethodChannel channel = const MethodChannel('app/secure_screen'),
    bool? isAndroid,
  }) : _channel = channel,
       _isAndroid = isAndroid;

  final MethodChannel _channel;
  final bool? _isAndroid;
  int _holders = 0;

  bool get _supported =>
      _isAndroid ??
      (!kIsWeb && defaultTargetPlatform == TargetPlatform.android);

  @override
  Future<void> acquire() async {
    _holders++;
    if (_holders == 1) await _call('enable');
  }

  @override
  Future<void> release() async {
    if (_holders == 0) return;
    _holders--;
    if (_holders == 0) await _call('disable');
  }

  /// Never throws: a screen must still open if the platform refuses.
  Future<void> _call(String method) async {
    if (!_supported) return;
    try {
      await _channel.invokeMethod<void>(method);
    } on PlatformException catch (error) {
      if (kDebugMode) debugPrint('Secure screen $method failed: ${error.code}');
    } on MissingPluginException {
      // A test, or a build without the channel: nothing to protect with.
    }
  }
}
