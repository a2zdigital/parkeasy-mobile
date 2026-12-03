/// The brand images, by role. Replace the files; never change these names.
/// What each file must be is in docs/design/brand-assets.md.
abstract final class BrandAssets {
  /// The mark alone, on a transparent background, for light surfaces.
  static const String mark = 'assets/brand/logo_mark.png';

  /// The mark alone, reversed (white V, light-blue pin), for the navy surface.
  static const String markOnDark = 'assets/brand/logo_mark_on_dark.png';

  /// Mark and wordmark, for light surfaces.
  static const String fullOnLight = 'assets/brand/logo_full_on_light.png';

  /// Mark and wordmark, for the navy surface.
  static const String fullOnDark = 'assets/brand/logo_full_on_dark.png';

  /// The wordmark alone, reversed, for the navy surface. Drawn artwork:
  /// the name is never set in a font as a logo.
  static const String wordmarkOnDark = 'assets/brand/logo_wordmark_on_dark.png';

  /// Source image for the launcher icon. Not shown inside the app.
  static const String appIcon = 'assets/brand/app_icon.png';

  static const List<String> all = [
    mark,
    markOnDark,
    fullOnLight,
    fullOnDark,
    wordmarkOnDark,
    appIcon,
  ];
}
