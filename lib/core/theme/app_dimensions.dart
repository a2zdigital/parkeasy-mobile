import 'package:app/core/theme/app_colors.dart';
import 'package:flutter/widgets.dart';

/// Spacing on a 4-point grid. Values: docs/design/tokens.md.
abstract final class AppSpace {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
}

/// Fixed sizes of the layout.
abstract final class AppSize {
  /// The number-plate scanner's guide: its share of the screen width and
  /// its width to height. Wide enough for a one-line plate, tall enough for
  /// a two-line one.
  static const double plateGuideWidthFactor = 0.86;
  static const double plateGuideAspect = 2.6;

  /// Room kept free at the bottom of Explore's list and map while the
  /// active booking card is pinned over them, so it hides nothing.
  static const double activeBookingCardReserve = 148;
  static const double screenPadding = 20;
  static const double screenPaddingCompact = 16;

  /// Below this width the compact screen padding is used.
  static const double compactWidth = 360;

  /// Welcome content stays this narrow on tablets and wide windows.
  static const double readableWidth = 480;

  /// Below this height the sign-in header drops its mark.
  static const double shortHeight = 640;

  /// A signed-in page's header keeps its large title and hero only when the page
  /// has at least this much height, after the tab bar and keyboard.
  static const double roomyHeight = 600;

  /// Signed-in pages stay this narrow on tablets and wide windows.
  static const double contentWidth = 640;

  /// A signed-in tab's header, without the status bar: where the page's
  /// first card is over its foot, and where nothing is.
  static const double dayHeader = 194;
  static const double dayHeaderPlain = 148;

  /// The tallest building in it.
  static const double dayCity = 76;

  /// How far it reaches behind a search box or tabs, and behind the
  /// profile card with its photo circle.
  static const double controlOverlap = 38;
  static const double profileOverlap = 84;

  /// Its title bar with a greeting above the title.
  static const double greetingBarHeight = 72;

  /// The photo circle on Profile.
  static const double profilePhoto = 92;

  /// The mark above a sign-in step.
  static const double headerMark = 64;

  /// The mark on the welcome screen, and the wordmark under it (half as
  /// wide again as the mark, as in the stacked logo).
  static const double welcomeMark = 112;
  static const double welcomeWordmark = 32;

  static const double touchTarget = 48;
  static const double primaryButtonHeight = 52;

  /// The gate's big scan actions: easy to hit with a glove, one-handed.
  static const double gateActionHeight = 72;

  /// The widest the gate's facility chip grows in the top bar.
  static const double gateFacilityChipMaxWidth = 160;

  /// The success or failure mark on the gate's result card.
  static const double gateResultIcon = 56;
  static const double controlHeight = 48;
  static const double inputHeight = 52;
  static const double icon = 24;

  /// The tinted square behind a row's icon.
  static const double iconTile = 36;
  static const double iconSmall = 20;
  static const double spinner = 20;

  /// A spinner inside a filled icon button, a little smaller than [spinner].
  static const double spinnerSmall = 18;

  /// An icon inside a line of small text, and how far it is lowered to sit
  /// on the text's first line.
  static const double iconInline = 14;
  static const double iconInlineOffset = 2;

  /// The bottom navigation bar, without the safe area.
  static const double tabBarHeight = 68;

  /// The shortest a list row may be.
  static const double listRowMinHeight = 56;

  /// A facility photo's thumbnail in the owner's photo list (4 by 3).
  static const double photoThumbWidth = 72;
  static const double photoThumbHeight = 54;

  /// A plain progress bar (a checklist's progress, not loading).
  static const double progressBarHeight = 6;

  /// The star beside a facility's rating summary, and the stars on one
  /// review.
  static const double ratingStar = 18;
  static const double ratingStarSmall = 16;

  /// The stars a customer taps to rate: in the rating sheet, and in the
  /// card after a booking.
  static const double ratingStarInput = 40;
  static const double ratingStarInputCompact = 36;

  /// The pin on the location picker's map.
  static const double mapPin = 48;

  /// A price pin on the Explore map: its height and its text size. The
  /// pin is drawn as a picture, so these are in logical pixels.
  static const double mapMarkerHeight = 30;
  static const double mapMarkerText = 13;

  /// The colour dot in the map legend.
  static const double legendDot = 10;
  static const double borderWidth = 1;
  static const double focusBorderWidth = 2;
}

/// Corner radii.
abstract final class AppRadius {
  static const double small = 8;
  static const double control = 12;
  static const double card = 16;
  static const double sheet = 24;
  static const double pill = 999;

  static const BorderRadius smallAll = BorderRadius.all(Radius.circular(small));
  static const BorderRadius controlAll = BorderRadius.all(
    Radius.circular(control),
  );
  static const BorderRadius cardAll = BorderRadius.all(Radius.circular(card));
  static const BorderRadius sheetTop = BorderRadius.vertical(
    top: Radius.circular(sheet),
  );
  static const BorderRadius sheetBottom = BorderRadius.vertical(
    bottom: Radius.circular(sheet),
  );
  static const BorderRadius pillAll = BorderRadius.all(Radius.circular(pill));
}

/// Elevation. Cards sit on the canvas with a hairline border and a very
/// soft navy shadow; nothing else floats except sheets and dialogs.
abstract final class AppShadows {
  static List<BoxShadow> card(AppColors colors) => [
    BoxShadow(
      color: colors.shadow.withValues(alpha: 0.05),
      blurRadius: 12,
      offset: const Offset(0, 2),
    ),
  ];

  /// Material elevation of a dropdown under a search box.
  static const double dropdownElevation = 4;

  static List<BoxShadow> raised(AppColors colors) => [
    BoxShadow(
      color: colors.shadow.withValues(alpha: 0.12),
      blurRadius: 24,
      offset: const Offset(0, 8),
    ),
  ];
}

/// Durations and curves. Motion explains a change of state, nothing else.
abstract final class AppMotion {
  static const Duration fast = Duration(milliseconds: 100);
  static const Duration base = Duration(milliseconds: 200);
  static const Duration slow = Duration(milliseconds: 300);

  /// After a check-in or check-out, how long the result stays before the
  /// gate is ready for the next car.
  static const Duration gateReady = Duration(milliseconds: 1500);

  /// The delay between items of a list that arrive one after another.
  static const Duration stagger = Duration(milliseconds: 40);

  /// The logo, tagline and ways in arriving on the welcome screen, once,
  /// right after the system launch screen.
  static const Duration brandIntro = Duration(milliseconds: 1200);

  /// A money total counting up when it loads.
  static const Duration countUp = Duration(milliseconds: 700);
  static const Curve countUpCurve = Curves.easeOutCubic;

  /// How small a pressed card gets, and how small something revealed
  /// starts.
  static const double pressedScale = 0.98;
  static const double revealStartScale = 0.94;

  /// How far a new page rises as it fades in, as a share of its height.
  static const double pageRise = 0.03;

  static const Curve enter = Curves.easeOut;
  static const Curve exit = Curves.easeIn;
}

/// Empty space of a token size, between children of a row or column.
class Gap extends StatelessWidget {
  const Gap(this.size, {super.key});

  const Gap.xs({super.key}) : size = AppSpace.xs;
  const Gap.sm({super.key}) : size = AppSpace.sm;
  const Gap.md({super.key}) : size = AppSpace.md;
  const Gap.lg({super.key}) : size = AppSpace.lg;
  const Gap.xl({super.key}) : size = AppSpace.xl;
  const Gap.xxl({super.key}) : size = AppSpace.xxl;

  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(dimension: size);
}
