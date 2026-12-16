# Design Tokens

The only visual values a widget may use. In code they live in `lib/core/theme` and are read through the theme (`context.colors`, `context.space`, `Theme.of(context).textTheme`). A literal value outside `lib/core/theme` fails review. (`Colors.transparent` is the one literal allowed.)

> **Status:** **Implemented** in `lib/core/theme`. A test recalculates every contrast ratio below from the tokens.

## Colour

### Brand

| Token | Value | Use |
|---|---|---|
| `brandNavy` | `#0B2463` | Launch and sign-in background, owner dashboard header, dark surfaces |
| `primary` | `#0A66E6` | Filled buttons, links, selected states, the user's location. A shade deeper than the logo's Blue 600 (`#0A6CF0`) so text passes contrast on `canvas` |
| `primaryPressed` | `#0857C2` | Pressed primary; text on `primaryContainer` |
| `primaryContainer` | `#E6F0FE` | Selected chip, tonal button, info banner background |
| `accentTeal` | `#16B8C8` | Map highlights, availability marker. **Never text on a light surface** |
| `onPrimary`, `onNavy` | `#FFFFFF` | Text and icons on `primary` and `brandNavy` |

### Neutrals

| Token | Value | Use |
|---|---|---|
| `canvas` | `#F5F7FB` | Screen background |
| `surface` | `#FFFFFF` | Cards, sheets, inputs, app bar |
| `surfaceSubtle` | `#EDF1F7` | Segmented control track, skeletons, neutral chip |
| `border` | `#DCE3EE` | Card outlines, dividers. Decorative only |
| `borderControl` | `#8693A6` | Outline of inputs, checkboxes and outlined buttons |
| `textPrimary` | `#172238` | Titles, body, prices |
| `textSecondary` | `#596579` | Supporting text, metadata, placeholders |
| `textDisabled` | `#98A2B3` | Disabled labels only |

### Special purpose

| Token | Value | Use |
|---|---|---|
| `rating` | `#FFA000` | A chosen star in the rating sheet. 2.04 to 1 on `surface`, below the 3 to 1 for graphics, so it is never the only signal: a chosen star is filled and an unchosen one is an outline in `textSecondary` (5.90 to 1), and each star has a label. Facility scores and review stars use `warning` |
| `onCamera` | `#FFFFFF` | Text over the live camera picture in the QR and number-plate scanners |
| `cameraScrim` | `#000000` at 60 % | Dims the camera picture around the number-plate guide |
| `qrBackground` | `#FFFFFF` | Behind a QR code: scanners need dark modules on a light background, whatever the theme |

### Status

Each tone has a solid colour (icons, text on white, filled banners), a container (chip background) and a strong colour (text on the container).

| Tone | Solid | Container | Strong | Means |
|---|---|---|---|---|
| `success` | `#16845B` | `#E3F4EC` | `#0F6B49` | Confirmed, paid, completed |
| `warning` | `#A96500` | `#FFF1DB` | `#8A5300` | Waiting: for approval, for payment |
| `danger` | `#C33745` | `#FCE8EA` | `#A82C3A` | Error, cancelled, rejected, unavailable, destructive action |
| `info` | `#245BFF` | `#E8EEFF` | `#1B47CC` | Neutral information |
| `available` | `#16B8C8` | `#E0F5F7` | `#0B6F79` | Space available |
| `neutral` | `#596579` | `#EDF1F7` | `#596579` | Finished without event: expired, no-show, past |

Green means *confirmed*, never merely *available*: availability has its own teal tone, so a user never mistakes "there is space" for "you have a booking".

### Checked contrast

Calculated with the WCAG formula. Text needs 4.5 to 1; large text (24 px, or 18.66 px bold) and control outlines need 3 to 1.

| Foreground on background | Ratio | Result |
|---|---|---|
| `onPrimary` on `primary` | 5.18 | Pass |
| `onPrimary` on `primaryPressed` | 6.66 | Pass |
| `onNavy` on `brandNavy` | 14.52 | Pass |
| `primary` on `surface` | 5.18 | Pass |
| `primary` on `canvas` | 4.83 | Pass |
| `primaryPressed` on `primaryContainer` | 5.79 | Pass |
| `textPrimary` on `surface` / `canvas` | 15.88 / 14.81 | Pass |
| `textSecondary` on `surface` / `canvas` / `surfaceSubtle` | 5.90 / 5.50 / 5.20 | Pass |
| `success` on `surface` | 4.68 | Pass |
| `successStrong` on `successContainer` | 5.72 | Pass |
| `warning` on `surface` | 4.62 | Pass |
| `warningStrong` on `warningContainer` | 5.68 | Pass |
| `danger` on `surface` | 5.31 | Pass |
| `dangerStrong` on `dangerContainer` | 5.79 | Pass |
| `availableStrong` on `availableContainer` | 5.21 | Pass |
| `onPrimary` on `success` / `danger` (filled) | 4.68 / 5.31 | Pass |
| `borderControl` on `surface` | 3.12 | Pass (control outline) |
| `border` on `surface` | 1.29 | Decorative only; never the sole boundary of a control |
| `accentTeal` on `surface` | 2.41 | **Fail for text.** Shapes and markers only, always with a label |
| `textDisabled` on `surface` | 2.58 | Allowed only for disabled controls, which are exempt |
| `rating` on `surface` | 2.04 | **Fail for graphics alone.** Only with the filled shape and a label, as above |

Rejected values and the reasons are in [review-notes.md](review-notes.md). **A new colour pair is added to this table, with its ratio, before it is used.**

### Rules

- Colours are read by role (`context.colors.textSecondary`), never by hue.
- Do not use opacity to make a lighter text colour; use the token. The exceptions are the opacity tokens below, on navy and brand-blue surfaces.
- `ShaderMask` masks come from `AppMasks` (`fadeAtEnd`: a scrolling row fades out at its end).

### Opacity

`AppOpacity`, applied to a colour token with `withValues(alpha: …)`. No other alpha in a widget.

| Token | Value | Use |
|---|---|---|
| `secondaryOnNavy` | 0.85 | Supporting text on navy (launch tagline, sign-in subtitle) |
| `mutedOnNavy` | 0.75 | Labels on the brand-blue earnings card |
| `outlineOnNavy` | 0.5 | Outlined button outline on navy |
| `fillOnNavy`, `fillOnNavyPressed` | 0.06, 0.16 | Outlined button fill on navy, at rest and pressed |
| `tint` | 0.1 | Tinted circle behind a state icon; text button press on navy |
| `tintOnNavy` | 0.12 | The same circle on navy |

The night and day scenes (`welcome_scene.dart`, `day_scene.dart`, `skyline.dart`) keep their own light and proportions as named private constants in the painter: they are one illustration's geometry, not values any widget may reuse.
- Do not use Material's default `ColorScheme` roles that this table does not map. The mapping from these tokens to `ColorScheme` is written once in `lib/core/theme`.

## Typography

**Inter** 4.1, bundled in `assets/fonts` (weights 400, 500, 600, 700) so text never flashes or depends on the network. Licence: SIL Open Font Licence, kept beside the files.

| Token | Size / line height | Weight | Use |
|---|---|---|---|
| `display` | 30 / 38 | 700, -0.5 tracking | Launch screen message |
| `h1` | 26 / 34 | 700, -0.4 tracking | Screen title (large) |
| `h2` | 20 / 28 | 600, -0.2 tracking | Section heading, app bar title |
| `h3` | 17 / 24 | 600 | Facility name, card heading |
| `body` | 15 / 22 | 400 | Main content |
| `bodySmall` | 13 / 18 | 400 | Supporting detail |
| `label` | 12 / 16 | 500 | Chips, metadata, field labels |
| `button` | 15 / 20 | 600 | Buttons |
| `price` | 17 / 24 | 600, tabular figures | Prices and totals |

- Eight text styles and one numeric variant. There is no ninth.
- Prices, durations, counts and countdowns use tabular figures so digits do not shift.
- Sentence case everywhere. No all-capitals labels, no weight below 400, no text under 12 px.
- Sizes are logical pixels and scale with the user's text-size setting. Layouts are built to hold 200%.
- Letter spacing is Inter's default.

## Spacing

A 4-point grid.

| Token | Value | Typical use |
|---|---|---|
| `xs` | 4 | Icon to its label |
| `sm` | 8 | Between related items; chip gaps |
| `md` | 12 | Between rows inside a card |
| `lg` | 16 | Card padding; between cards |
| `xl` | 24 | Between sections |
| `xxl` | 32 | Above a screen's first block; before the main action |

| Layout constant | Value |
|---|---|
| Screen horizontal padding | 20 (16 when the screen is narrower than 360) |
| Card padding | 16 |
| Gap between list cards | 12 |
| Minimum touch target | 48 by 48 |
| Primary button height | 52 |
| Secondary control height | 48 |
| Input height | 52 |
| Bottom navigation height (`tabBarHeight`) | 68, plus the safe area |
| Gate scan actions (`gateActionHeight`) | 72: Scan QR code and Scan number plate in gate mode |
| Gate result mark (`gateResultIcon`) | 56: the tick or cross on the gate's result |
| Gate facility chip (`gateFacilityChipMaxWidth`) | 160 at most, the name ellipsised |

Other fixed sizes in `AppSize`: `listRowMinHeight` 56, `photoThumbWidth` by `photoThumbHeight` 72 by 54, `progressBarHeight` 6, `iconInline` 14 (lowered `iconInlineOffset` 2 to sit on the first line), `spinnerSmall` 18, `ratingStar` 18, `ratingStarSmall` 16, `ratingStarInput` 40 and `ratingStarInputCompact` 36, `mapPin` 48, and the number-plate guide (`plateGuideWidthFactor` 0.86 of the screen width, `plateGuideAspect` 2.6 wide to 1 high). A dropdown under a search box has `AppShadows.dropdownElevation` 4.

Every screen respects the safe areas and the keyboard inset; the main action stays visible above the keyboard.

## Radius

| Token | Value | Use |
|---|---|---|
| `small` | 8 | Chips, tags, small thumbnails |
| `control` | 12 | Buttons, inputs, segmented controls |
| `card` | 16 | Cards |
| `sheet` | 24 | Bottom sheets and dialogs (top corners of a sheet) |
| `pill` | 999 | Status chips, filter chips |

## Elevation

Flat by default. A card is separated from the canvas by its white surface and a 1 px `border`, not a shadow.

| Level | Shadow | Use |
|---|---|---|
| 0 | None | Cards, inputs, app bar on a white screen |
| 1 | `0 1 3` navy at 8% | App bar and bottom bar when content scrolls beneath them |
| 2 | `0 8 24` navy at 12% | Bottom sheets, dialogs, map controls, the pinned action bar |

No coloured shadows, no glow, no blur behind surfaces.

## Motion

| Token | Value | Use |
|---|---|---|
| `fast` | 100 ms | Pressed state, toggles |
| `base` | 200 ms | Chips, expanding rows, fades |
| `slow` | 300 ms | Sheets, page transitions |
| Curve | Ease out (enter), ease in (exit) | |
| `stagger` | 40 ms | Between list items that arrive one after another |
| `gateReady` | 1500 ms | Gate mode: how long a check-in or check-out result stays before the gate is ready for the next car |
| `countUp` | 700 ms, ease out cubic (`countUpCurve`) | A money total counting up |
| `brandIntro` | 1200 ms | The welcome screen's opening, once |
| `pressedScale`, `revealStartScale`, `pageRise` | 0.98, 0.94, 3% | How far a press shrinks, a reveal grows from, a page rises |

Motion explains a change of state and nothing else. No looping animation except a progress indicator. When the device asks for reduced motion, transitions become fades.

The approved uses, all in `lib/core/motion/motion.dart` and all off with reduced motion:

| Widget | Use | Timing |
|---|---|---|
| `AppPageTransitionsBuilder` | Page changes (Android): fade with a 3% rise; iOS keeps its swipe-back slide | `slow` in, `base` back |
| `FadeSlideIn` | The first screenful of a list arrives: fade and rise 12 px, staggered 40 ms for the first six items | `slow` |
| `PressScale` | Buttons and tappable cards shrink to 98% while pressed | `fast` |
| `Reveal` | Something to act on appears: the check-in code and QR, a payment result | `slow` |
| `BrandIntro`, `IntroPart` | The welcome screen carries on from the system launch screen: the mark grows in (0–40%), the wordmark is uncovered left to right (25–65%), the tagline rises (50–80%), then the buttons (70–100%). Nothing hidden can be tapped | `brandIntro` |
| `CountUpText` | A loaded money total (owner earnings) counts up; screen readers get only the final figure | 700 ms |
| `AnimatedSwitcher` | A booking's status chip and banner cross-fade when the status changes | `base` |
| `AnimatedSize` | Sections that open (place matches, manual location options, coordinates) grow instead of jumping | `base` |
| Map pin drop | A pin placed by a tap drops the last 12 px into place | `base` |

The admin web follows the same table with CSS (`parkeasy-web-1/src/styles/tokens.css`, `polish.css`).

## Icons

Material Symbols, outlined, as shipped with Flutter (`Icons.*_outlined`): no icon package. 24 px by default, 20 px inside chips and dense rows, 1 colour. An icon that is the only content of a button has a semantic label. The logo mark is an image asset, not an icon.

## Names in code

| Token group | Access |
|---|---|
| Colours | `context.colors.<token>` (a `ThemeExtension`) |
| Text styles | `context.text.<token>` |
| Spacing and sizes | `AppSpace.<token>`, `AppSize.<token>`, and ready-made gaps (`Gap.lg()`) |
| Radius | `AppRadius.<token>` |
| Durations | `AppMotion.<token>` |
