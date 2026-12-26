import 'package:app/app/routes.dart';
import 'package:app/core/config/app_identity.dart';
import 'package:app/core/motion/motion.dart';
import 'package:app/core/theme/app_colors.dart';
import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:app/core/widgets/app_logo.dart';
import 'package:app/core/widgets/app_scaffold.dart';
import 'package:app/core/widgets/welcome_scene.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// The first screen for someone who is not signed in, carrying on from
/// the system launch screen: the mark, then the wordmark, then one line
/// over the city at night, then the ways in, on one [BrandIntro]
/// timeline. Nothing else.
class LaunchScreen extends StatelessWidget {
  const LaunchScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final text = context.text;

    return BrandIntro(
      child: AppScaffold(
        onNavy: true,
        background: const WelcomeScene(),
        body: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Gap.xl(),
            // The logo is drawn artwork; a screen reader hears the name once,
            // as the screen's heading.
            Semantics(
              header: true,
              label: appDisplayName,
              child: const ExcludeSemantics(
                child: Column(
                  children: [
                    IntroPart(
                      begin: 0,
                      end: 0.4,
                      effect: IntroEffect.reveal,
                      child: AppLogo(
                        variant: AppLogoVariant.markOnDark,
                        height: AppSize.welcomeMark,
                      ),
                    ),
                    Gap.lg(),
                    IntroPart(
                      begin: 0.25,
                      end: 0.65,
                      effect: IntroEffect.wipe,
                      child: AppLogo(
                        variant: AppLogoVariant.wordmarkOnDark,
                        height: AppSize.welcomeWordmark,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const Gap.lg(),
            IntroPart(
              begin: 0.5,
              end: 0.8,
              effect: IntroEffect.rise,
              child: Text(
                l10n.launchTagline,
                textAlign: TextAlign.center,
                style: text.body.copyWith(
                  color: colors.onNavy.withValues(
                    alpha: AppOpacity.secondaryOnNavy,
                  ),
                ),
              ),
            ),
            // Lifts the group above the middle, clear of the city.
            const Gap(AppSize.welcomeMark),
          ],
        ),
        bottom: IntroPart(
          begin: 0.7,
          end: 1,
          effect: IntroEffect.rise,
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppSize.readableWidth,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  PrimaryButton(
                    label: l10n.launchLogIn,
                    onPressed: () => context.push(Routes.phone),
                  ),
                  const Gap.md(),
                  SecondaryButton(
                    label: l10n.launchCreateAccount,
                    onNavy: true,
                    onPressed: () => context.push(Routes.registrationRole),
                  ),
                  const Gap.sm(),
                  TextAction(
                    label: l10n.launchGuardSignIn,
                    onNavy: true,
                    onPressed: () => context.push(Routes.guardSignIn),
                  ),
                  // Readable before signing up, as the stores require.
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: AppSpace.sm,
                    children: [
                      TextAction(
                        label: l10n.legalPrivacyPolicy,
                        onNavy: true,
                        onPressed: () => context.push(Routes.privacyPolicy),
                      ),
                      TextAction(
                        label: l10n.legalTermsConditions,
                        onNavy: true,
                        onPressed: () => context.push(Routes.termsConditions),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
