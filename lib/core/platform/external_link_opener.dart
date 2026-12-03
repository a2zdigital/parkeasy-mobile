import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

/// Opens a web page in the phone's own browser, outside the app, such as the
/// DigiLocker sign-in page. `url_launcher` is used only behind this
/// interface, so no feature imports it and tests replace it.
abstract interface class ExternalLinkOpener {
  /// Opens [url] in the browser. Returns false when nothing could open it.
  /// Only `https` pages are opened; any other address returns false.
  Future<bool> open(Uri url);
}

final externalLinkOpenerProvider = Provider<ExternalLinkOpener>(
  (ref) => const UrlLauncherLinkOpener(),
);

/// [ExternalLinkOpener] with `url_launcher`, in an external application
/// (the browser), never a web view inside the app.
class UrlLauncherLinkOpener implements ExternalLinkOpener {
  const UrlLauncherLinkOpener();

  @override
  Future<bool> open(Uri url) async {
    if (url.scheme != 'https' || url.host.isEmpty) return false;
    try {
      return await launchUrl(url, mode: LaunchMode.externalApplication);
    } on PlatformException {
      return false;
    }
  }
}
