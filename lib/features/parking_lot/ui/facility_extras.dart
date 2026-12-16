import 'package:app/core/theme/app_colors.dart';
import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/widgets/app_card.dart';
import 'package:app/core/widgets/status_chip.dart';
import 'package:app/features/parking_lot/data/models/amenity.dart';
import 'package:app/features/parking_lot/data/models/facility_gate.dart';
import 'package:app/features/parking_lot/data/models/gate_type.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';

/// The words for a gate's type.
String gateTypeText(AppLocalizations l10n, GateType type) => switch (type) {
  GateType.entry => l10n.gateTypeEntry,
  GateType.exit => l10n.gateTypeExit,
  GateType.both => l10n.gateTypeBoth,
  GateType.unknown => l10n.gateTypeUnknown,
};

/// A small photo with a fallback when it cannot be loaded. The URL is
/// signed and may have expired; reading the facility again renews it.
class PhotoThumb extends StatelessWidget {
  const PhotoThumb({required this.url, required this.label, super.key});

  final String url;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      image: true,
      label: label,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.small),
        child: SizedBox(
          width: AppSize.photoThumbWidth,
          height: AppSize.photoThumbHeight,
          child: Image.network(
            url,
            fit: BoxFit.cover,
            excludeFromSemantics: true,
            errorBuilder: (context, _, _) => ColoredBox(
              color: colors.surfaceSubtle,
              child: Icon(
                Icons.image_not_supported_outlined,
                color: colors.textSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A facility's gates: name and type, with the photo when there is one.
class GateList extends StatelessWidget {
  const GateList({required this.gates, super.key});

  final List<FacilityGate> gates;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = context.text;
    final colors = context.colors;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (index, gate) in gates.indexed) ...[
            if (index > 0) const Gap.sm(),
            MergeSemantics(
              child: Row(
                children: [
                  if (gate.photoUrl case final url?) ...[
                    PhotoThumb(url: url, label: l10n.gatePhotoOf(gate.name)),
                    const Gap.md(),
                  ] else ...[
                    ExcludeSemantics(
                      child: Icon(
                        Icons.door_sliding_outlined,
                        size: AppSize.iconSmall,
                        color: colors.textSecondary,
                      ),
                    ),
                    const Gap.md(),
                  ],
                  Expanded(child: Text(gate.name, style: text.body)),
                  const Gap.sm(),
                  Text(
                    gateTypeText(l10n, gate.type),
                    style: text.bodySmall.copyWith(color: colors.textSecondary),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// What a facility offers, each with the owner's photos of it, if any.
class AmenityList extends StatelessWidget {
  const AmenityList({required this.amenities, super.key});

  final List<Amenity> amenities;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = context.text;
    final withPhotos = amenities.where((a) => a.photos.isNotEmpty).toList();
    final plain = amenities.where((a) => a.photos.isEmpty).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (plain.isNotEmpty)
          Wrap(
            spacing: AppSpace.sm,
            runSpacing: AppSpace.sm,
            children: [
              for (final amenity in plain)
                StatusChip(tone: StatusTone.neutral, label: amenity.name),
            ],
          ),
        for (final amenity in withPhotos) ...[
          const Gap.md(),
          Text(amenity.name, style: text.body),
          const Gap.xs(),
          Wrap(
            spacing: AppSpace.sm,
            runSpacing: AppSpace.sm,
            children: [
              for (final (index, photo) in amenity.photos.indexed)
                PhotoThumb(
                  url: photo.url,
                  label: l10n.amenityPhotoOf(
                    amenity.name,
                    index + 1,
                    amenity.photos.length,
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}
