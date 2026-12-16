import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/widgets/brand_chrome.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// The frame of every screen: canvas colour, safe areas, the standard
/// horizontal padding, scrolling content, and an action area that stays
/// above the keyboard. No screen sets its own padding.
class AppScaffold extends StatelessWidget {
  const AppScaffold({
    required this.body,
    this.title,
    this.actions,
    this.bottom,
    this.onNavy = false,
    this.background,
    this.hero,
    this.greeting,
    this.centerTitle = false,
    this.headerOverlap = 0,
    this.scrollable = true,
    this.floatingAction,
    super.key,
  });

  /// Shown in the top bar. Without it there is no top bar.
  final String? title;
  final List<Widget>? actions;
  final Widget body;

  /// Pinned under the content: the screen's main action.
  final Widget? bottom;

  /// The navy brand surface: launch and start-up only.
  final bool onNavy;

  /// Fills the whole screen behind everything, including the system bars:
  /// the welcome screen only.
  final Widget? background;

  /// In a signed-in area, what the page is about, shown in its header.
  /// Only for a scrolling page; pages elsewhere show it themselves.
  final PageHero? hero;

  /// In a signed-in area, a short line above a tab's title.
  final String? greeting;
  final bool centerTitle;

  /// In a signed-in area, how far a tab's header reaches behind the page,
  /// so that the page's first card or control is over the city. The page
  /// must open with something filled, not with text.
  final double headerOverlap;

  /// False for screens whose body manages its own scrolling (lists).
  final bool scrollable;

  /// A floating action over the content, bottom end: the gate's Walk-in.
  final Widget? floatingAction;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final title = this.title;
    if (title != null && BrandChrome.isOn(context)) {
      return _BrandPage(page: this, title: title);
    }

    final bottom = this.bottom;
    final background = this.background;
    final padding = MediaQuery.sizeOf(context).width < AppSize.compactWidth
        ? AppSize.screenPaddingCompact
        : AppSize.screenPadding;

    Widget content = Padding(
      padding: EdgeInsets.symmetric(horizontal: padding),
      child: body,
    );
    if (scrollable) {
      // Fills the height when the content is short (so a centred body is
      // centred) and scrolls when it is long or the text is large.
      content = LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: padding),
              child: body,
            ),
          ),
        ),
      );
    }

    final page = SafeArea(
      child: Column(
        children: [
          Expanded(child: content),
          if (bottom != null)
            Padding(
              padding: EdgeInsets.fromLTRB(
                padding,
                AppSpace.md,
                padding,
                AppSpace.lg,
              ),
              child: bottom,
            ),
        ],
      ),
    );

    final scaffold = Scaffold(
      backgroundColor: onNavy ? colors.brandNavy : colors.canvas,
      floatingActionButton: floatingAction,
      appBar: title == null
          ? null
          : AppBar(title: Text(title), actions: actions),
      body: background == null
          ? page
          : Stack(
              children: [
                Positioned.fill(child: background),
                Positioned.fill(child: page),
              ],
            ),
    );

    // Light status bar icons on navy; dark ones would not be seen.
    return onNavy
        ? AnnotatedRegion<SystemUiOverlayStyle>(
            value: SystemUiOverlayStyle.light,
            child: scaffold,
          )
        : scaffold;
  }
}

/// An [AppScaffold] inside [BrandChrome]: the signed-in header, then the
/// page, no wider than [AppSize.contentWidth].
class _BrandPage extends StatelessWidget {
  const _BrandPage({required this.page, required this.title});

  final AppScaffold page;
  final String title;

  @override
  Widget build(BuildContext context) {
    final bottom = page.bottom;
    final hero = page.hero;
    assert(hero == null || page.scrollable, 'A hero needs a scrolling page.');
    final padding = MediaQuery.sizeOf(context).width < AppSize.compactWidth
        ? AppSize.screenPaddingCompact
        : AppSize.screenPadding;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: context.colors.canvas,
        floatingActionButton: page.floatingAction,
        // The height left after the tab bar and the keyboard. The shell has
        // already taken the keyboard out of MediaQuery, so it is not there.
        body: LayoutBuilder(
          builder: (context, room) {
            final compact = room.maxHeight < AppSize.roomyHeight;

            return Column(
              children: [
                BrandHeader(
                  title: title,
                  compact: compact,
                  actions: page.actions,
                  hero: hero,
                  greeting: page.greeting,
                  centerTitle: page.centerTitle,
                  overlap: page.headerOverlap,
                ),
                Expanded(
                  child: SafeArea(
                    top: false,
                    bottom: bottom == null,
                    child: page.scrollable
                        ? LayoutBuilder(
                            builder: (context, constraints) =>
                                SingleChildScrollView(
                                  child: ConstrainedBox(
                                    constraints: BoxConstraints(
                                      minHeight: constraints.maxHeight,
                                    ),
                                    child: _Width(
                                      padding: padding,
                                      child: hero == null
                                          ? page.body
                                          // Always two children, so the body
                                          // keeps its state when the hero
                                          // moves in or out of the header.
                                          : Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.stretch,
                                              children: [
                                                if (compact)
                                                  InlineHero(hero: hero)
                                                else
                                                  const SizedBox.shrink(),
                                                page.body,
                                              ],
                                            ),
                                    ),
                                  ),
                                ),
                          )
                        : _Width(padding: padding, child: page.body),
                  ),
                ),
                if (bottom != null)
                  SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.only(
                        top: AppSpace.md,
                        bottom: AppSpace.lg,
                      ),
                      child: _Width(padding: padding, child: bottom),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// The page's side padding, centred and capped on a wide screen.
class _Width extends StatelessWidget {
  const _Width({required this.padding, required this.child});

  final double padding;
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final side =
          ((constraints.maxWidth - AppSize.contentWidth) / 2).clamp(
            0.0,
            double.infinity,
          ) +
          padding;

      return Padding(
        padding: EdgeInsets.symmetric(horizontal: side),
        child: child,
      );
    },
  );
}
