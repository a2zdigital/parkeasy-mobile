# Brand Assets

The logo and icon files. The mark is a V whose arm becomes a road running into a map pin with a P, in Navy 900 `#0B2463` and Blue 600 `#0A6CF0`. The wordmark is drawn artwork: never set "VIRAMO" in a font as a logo.

## Master artwork

Vector masters are in [`docs/design/brand/`](brand/). Every PNG below is rendered from them; to change the artwork, change the masters and render again.

| File | What it is |
|---|---|
| `mark.svg` | The mark, for light surfaces |
| `mark-on-dark.svg` | The mark reversed (white V, Blue 400 `#3D8BFF` pin), for navy and dark surfaces |
| `mark-small.svg` | The mark without lane markings, for 48 px and below |
| `logo-horizontal-on-light.svg`, `logo-horizontal-on-dark.svg` | Mark and wordmark side by side |
| `app-icon.svg` | The launcher icon: the reversed mark on navy, inside the central 62% |

## Files the app loads

Paths are constants in `lib/core/config/brand_assets.dart` (`BrandAssets.mark` and so on); a test fails if a file is missing or renamed. Widgets use the `AppLogo` component, never `Image.asset` with a path.

| File | `AppLogoVariant` | Size | Background |
|---|---|---|---|
| `assets/brand/logo_mark.png` | `mark` | 1024 × 777 | Transparent; for light surfaces |
| `assets/brand/logo_mark_on_dark.png` | `markOnDark` | 1024 × 777 | Transparent; for navy surfaces |
| `assets/brand/logo_full_on_light.png` | `fullOnLight` | 1600 × 257 | Transparent |
| `assets/brand/logo_full_on_dark.png` | `fullOnDark` | 1600 × 257 | Transparent |
| `assets/brand/logo_wordmark_on_dark.png` | `wordmarkOnDark` | 1600 × 236 | Transparent; the welcome screen, under the mark |
| `assets/brand/app_icon.png` | (not shown in the app) | 1024 × 1024 | Navy, **no alpha channel**: the App Store rejects transparency |

## Launcher icons and launch screens

- **Android launcher:** `mipmap-*/ic_launcher.png` (48 to 192 px, rounded square for Android 7 and below) and the adaptive icon in `mipmap-anydpi-v26/ic_launcher.xml`: navy background, foreground `ic_launcher_foreground.png` with the mark inside the 66 dp safe circle, and `ic_launcher_monochrome.png` for themed icons on Android 13+.
- **Android launch screen:** navy with the full logo, mark above wordmark (`drawable/launch_background.xml`, `drawable-xxxhdpi/splash_logo.png`, 1020 × 782). Android 12+ allows only an icon in the centre, so `values-v31/styles.xml` shows the launcher foreground there and the wordmark at the bottom (`windowSplashScreenBrandingImage`, `drawable-xxxhdpi/splash_branding.png`, 800 × 320, the 200 × 80 dp limit).
- **iOS:** `AppIcon.appiconset` (all sizes, no alpha; 1024 px with lane markings, smaller sizes with the small mark) and `LaunchScreen.storyboard` (navy background, `LaunchImage`: the full logo, 220 × 169 pt).
- Colours for these live in `android/app/src/main/res/values/colors.xml` and must match `brandNavy` in `lib/core/theme/app_colors.dart`.

After the system launch screen, the welcome screen plays the logo in: see `BrandIntro` in [tokens.md](tokens.md) (Motion).

The name shown under the icon comes from `app_identity.json`.
