import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';

/// Explains why Explore asks for the location before the phone's own
/// prompt. True for "Allow location"; false for "Not now" or dismissed.
Future<bool> showLocationPrimerSheet(BuildContext context) async =>
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (context) => const LocationPrimerSheet(),
    ) ??
    false;

class LocationPrimerSheet extends StatelessWidget {
  const LocationPrimerSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final text = context.text;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Icon(
              Icons.near_me_outlined,
              size: AppSize.icon,
              color: colors.primary,
            ),
            const Gap.md(),
            Semantics(
              header: true,
              child: Text(l10n.locationPrimerTitle, style: text.h3),
            ),
            const Gap.sm(),
            Text(
              l10n.locationPrimerBody,
              style: text.body.copyWith(color: colors.textSecondary),
            ),
            const Gap.lg(),
            PrimaryButton(
              label: l10n.locationPrimerAllow,
              onPressed: () => Navigator.of(context).pop(true),
            ),
            const Gap.sm(),
            SecondaryButton(
              label: l10n.locationPrimerNotNow,
              onPressed: () => Navigator.of(context).pop(false),
            ),
          ],
        ),
      ),
    );
  }
}
