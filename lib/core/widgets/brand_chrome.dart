import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/widgets/day_scene.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Gives every `AppScaffold` with a title below it the signed-in header:
/// the city of the sign-in steps, by day. The customer and owner areas turn
/// it on.
class BrandChrome extends InheritedWidget {
  const BrandChrome({required super.child, super.key});

  static bool isOn(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<BrandChrome>() != null;

  @override
  bool updateShouldNotify(BrandChrome oldWidget) => false;
}

/// What a page is about (such as a facility), under the title bar. Where
/// the screen is too short for that it opens the page instead.
@immutable
class PageHero {
  const PageHero({required this.title, this.subtitle});

  final String title;
  final String? subtitle;
}

/// The header of a signed-in page. It stays in place while the page
/// scrolls.
///
///  - A tab's first page has a large title over the daytime city. The page
///    can lie over the city's foot: see [overlap].
///  - A page opened from it has the back button and a smaller title on
///    plain sky, so the detail below has the room.
///  - With a [hero], the hero is under the bar, over the city.
///
/// When [compact] (a short screen, or the keyboard is open) only the bar is
/// left, on plain sky.
class BrandHeader extends StatelessWidget {
  const BrandHeader({
    required this.title,
    required this.compact,
    this.greeting,
    this.centerTitle = false,
    this.overlap = 0,
    this.actions,
    this.hero,
    super.key,
  });

  final String title;

  /// A short line above the title, where there is room.
  final String? greeting;
  final bool centerTitle;
  final bool compact;

  /// How far the scene reaches below the header, behind the page.
  final double overlap;
  final List<Widget>? actions;
  final PageHero? hero;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final text = context.text;
    final theme = Theme.of(context);
    final hero = compact ? null : this.hero;
    final isTab = !(ModalRoute.of(context)?.canPop ?? false);
    final isLarge = isTab && !compact;
    final showCity = isLarge || hero != null;
    final overlap = isLarge ? this.overlap : 0.0;
    final greeting = isLarge ? this.greeting : null;
    final barHeight = greeting == null
        ? kToolbarHeight
        : AppSize.greetingBarHeight;

    final titleText = Text(
      title,
      overflow: TextOverflow.ellipsis,
      style: (isLarge ? text.h1 : text.h2).copyWith(color: colors.brandNavy),
    );
    final scene = DayScene(
      showCity: showCity,
      showSun: hero == null,
      lowSun: overlap == 0,
    );

    return Stack(
      // The scene goes on behind the page, which is painted over it.
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          bottom: -overlap,
          child: showCity
              ? scene
              : ClipRRect(borderRadius: AppRadius.sheetBottom, child: scene),
        ),
        SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Theme(
                // Text buttons in the bar are navy, which reads better than
                // blue on the sky.
                data: theme.copyWith(
                  textButtonTheme: TextButtonThemeData(
                    style: TextButton.styleFrom(
                      foregroundColor: colors.brandNavy,
                    ),
                  ),
                ),
                child: AppBar(
                  primary: false,
                  toolbarHeight: barHeight,
                  backgroundColor: Colors.transparent,
                  surfaceTintColor: Colors.transparent,
                  foregroundColor: colors.brandNavy,
                  scrolledUnderElevation: 0,
                  centerTitle: centerTitle,
                  titleSpacing: isTab ? AppSize.screenPadding : null,
                  systemOverlayStyle: SystemUiOverlayStyle.dark,
                  title: greeting == null
                      ? titleText
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              greeting,
                              overflow: TextOverflow.ellipsis,
                              style: text.bodySmall.copyWith(
                                color: colors.textPrimary,
                              ),
                            ),
                            titleText,
                          ],
                        ),
                  actions: actions,
                ),
              ),
              if (hero != null) _Hero(hero: hero),
              SizedBox(
                height: hero != null
                    ? AppSize.dayCity + AppSpace.md
                    : !isLarge
                    ? AppSpace.xs
                    : overlap > 0
                    ? AppSize.dayHeader - barHeight - overlap
                    : AppSize.dayHeaderPlain - barHeight,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.hero});

  final PageHero hero;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final text = context.text;
    final subtitle = hero.subtitle;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSize.screenPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              hero.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: text.h1.copyWith(color: colors.brandNavy),
            ),
          ),
          if (subtitle != null) ...[
            const Gap.xs(),
            Text(
              subtitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: text.bodySmall.copyWith(color: colors.textPrimary),
            ),
          ],
        ],
      ),
    );
  }
}

/// The hero as the opening of the page itself, where the header is compact.
class InlineHero extends StatelessWidget {
  const InlineHero({required this.hero, super.key});

  final PageHero hero;

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final subtitle = hero.subtitle;

    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(hero.title, style: text.h1),
          if (subtitle != null) ...[
            const Gap.xs(),
            Text(
              subtitle,
              style: text.bodySmall.copyWith(
                color: context.colors.textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
