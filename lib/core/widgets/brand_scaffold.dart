import 'package:app/core/motion/motion.dart';
import 'package:app/core/theme/app_colors.dart';
import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/widgets/app_logo.dart';
import 'package:app/core/widgets/welcome_scene.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// The frame of the sign-in and sign-up steps: the welcome screen's night
/// city with the step's title, then the form on a white sheet, and the
/// main action pinned above the keyboard.
///
/// On a short screen, and whenever the keyboard is open, the header drops
/// the mark and most of the city so the form keeps its room. It scrolls
/// away with the form when even that is not enough.
class BrandScaffold extends StatelessWidget {
  const BrandScaffold({
    required this.title,
    required this.body,
    required this.bottom,
    this.subtitle,
    super.key,
  });

  final String title;
  final String? subtitle;
  final Widget body;

  /// Pinned under the form: the step's main action.
  final Widget bottom;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final media = MediaQuery.of(context);
    final padding = media.size.width < AppSize.compactWidth
        ? AppSize.screenPaddingCompact
        : AppSize.screenPadding;
    final compact =
        media.viewInsets.bottom > 0 || media.size.height < AppSize.shortHeight;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: colors.surface,
        body: Column(
          children: [
            Expanded(
              // The sheet is the scaffold's own white. Painting it in
              // separate boxes over navy let hairlines of navy through
              // between them where sizes fall between pixels.
              child: SingleChildScrollView(
                // No pull past the top: it would show white above the sky.
                physics: const ClampingScrollPhysics(),
                child: Column(
                  children: [
                    _Header(
                      title: title,
                      subtitle: subtitle,
                      compact: compact,
                      padding: padding,
                    ),
                    SafeArea(
                      top: false,
                      bottom: false,
                      child: Padding(
                        padding: EdgeInsets.symmetric(horizontal: padding),
                        child: Align(
                          alignment: Alignment.topCenter,
                          child: _Readable(child: body),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  padding,
                  AppSpace.md,
                  padding,
                  AppSpace.lg,
                ),
                child: _Readable(child: bottom),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Full width on a phone, no wider than [AppSize.readableWidth] elsewhere.
class _Readable extends StatelessWidget {
  const _Readable({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: AppSize.readableWidth),
    child: SizedBox(width: double.infinity, child: child),
  );
}

/// The rounded top edge of the form's sheet, over the foot of the header.
/// Slightly taller than its corners: the sky behind it ends inside that
/// extra strip, so no line of navy can show under the edge.
class _SheetEdge extends StatelessWidget {
  const _SheetEdge({required this.color});

  static const double overlap = AppSize.focusBorderWidth;

  final Color color;

  @override
  Widget build(BuildContext context) => Positioned(
    left: 0,
    right: 0,
    bottom: 0,
    height: AppRadius.sheet + overlap,
    child: DecoratedBox(
      decoration: BoxDecoration(color: color, borderRadius: AppRadius.sheetTop),
    ),
  );
}

class _Header extends StatelessWidget {
  const _Header({
    required this.title,
    required this.subtitle,
    required this.compact,
    required this.padding,
  });

  final String title;
  final String? subtitle;
  final bool compact;
  final double padding;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final text = context.text;
    final subtitle = this.subtitle;
    final canGoBack = ModalRoute.of(context)?.canPop ?? false;

    return Stack(
      children: [
        // Ends inside the sheet's edge, so no sky shows below it.
        Positioned.fill(
          bottom: _SheetEdge.overlap,
          child: WelcomeScene(
            skylineOnly: true,
            cityHeight: WelcomeScene.skylineHeight(compact: compact),
          ),
        ),
        SafeArea(
          bottom: false,
          child: AnimatedSize(
            duration: reduceMotion(context) ? Duration.zero : AppMotion.base,
            curve: AppMotion.enter,
            alignment: Alignment.topCenter,
            child: Column(
              children: [
                SizedBox(
                  height: AppSize.touchTarget + AppSpace.sm,
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: canGoBack ? BackButton(color: colors.onNavy) : null,
                  ),
                ),
                if (!compact) ...[
                  const ExcludeSemantics(
                    child: AppLogo(
                      variant: AppLogoVariant.markOnDark,
                      height: AppSize.headerMark,
                    ),
                  ),
                  const Gap.lg(),
                ],
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: padding),
                  child: _Readable(
                    child: Column(
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            title,
                            textAlign: TextAlign.center,
                            style: (compact ? text.h2 : text.h1).copyWith(
                              color: colors.onNavy,
                            ),
                          ),
                        ),
                        if (subtitle != null) ...[
                          const Gap.sm(),
                          Text(
                            subtitle,
                            textAlign: TextAlign.center,
                            style: text.body.copyWith(
                              color: colors.onNavy.withValues(
                                alpha: AppOpacity.secondaryOnNavy,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                // Keeps the text clear of the city, then the sheet's edge.
                SizedBox(
                  height:
                      WelcomeScene.skylineHeight(compact: compact) +
                      AppSpace.lg,
                ),
              ],
            ),
          ),
        ),
        _SheetEdge(color: colors.surface),
      ],
    );
  }
}
