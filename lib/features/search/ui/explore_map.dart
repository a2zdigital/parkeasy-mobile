import 'package:app/app/routes.dart';
import 'package:app/core/maps/marker_map.dart';
import 'package:app/core/money/money_format.dart';
import 'package:app/core/theme/app_colors.dart';
import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/widgets/api_error_text.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:app/core/widgets/app_card.dart';
import 'package:app/core/widgets/status_chip.dart';
import 'package:app/features/search/data/models/parking_lot_marker.dart';
import 'package:app/features/search/state/explore_notifier.dart';
import 'package:app/features/search/state/map_search_notifier.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// The colour of a pin, by how many spaces are free.
StatusTone markerTone(MarkerAvailability availability) =>
    switch (availability) {
      MarkerAvailability.available => StatusTone.available,
      MarkerAvailability.limited => StatusTone.warning,
      MarkerAvailability.full => StatusTone.danger,
      MarkerAvailability.unknown => StatusTone.neutral,
    };

String availabilityName(AppLocalizations l10n, MarkerAvailability a) =>
    switch (a) {
      MarkerAvailability.available => l10n.mapAvailable,
      MarkerAvailability.limited => l10n.mapLimited,
      MarkerAvailability.full => l10n.mapFull,
      MarkerAvailability.unknown => l10n.mapUnknown,
    };

String _price(AppLocalizations l10n, ParkingLotMarker marker) =>
    switch (marker.fromHourlyRate) {
      final rate? => formatMoney(rate, compact: true),
      null => l10n.mapDailyOnly,
    };

/// The text on a pin: the price, and "Full" when nothing is free, so the
/// colour is never the only sign.
String markerLabel(AppLocalizations l10n, ParkingLotMarker marker) =>
    marker.availability == MarkerAvailability.full
    ? l10n.mapPinFull(_price(l10n, marker))
    : _price(l10n, marker);

/// Explore's map: the facilities in view as priced pins, coloured by free
/// spaces, a legend, what the search found, and the card of a tapped pin.
class ExploreMap extends ConsumerWidget {
  const ExploreMap({
    this.onUseMyLocation,
    this.locating = false,
    this.bottomInset = 0,
    super.key,
  });

  /// Room covered at the bottom (the active booking card), kept clear of
  /// the pin card, the location button and the map's own controls.
  final double bottomInset;

  /// "Use my location" on the map: centres it on the phone, asking for the
  /// permission when needed. Hidden when null.
  final VoidCallback? onUseMyLocation;

  /// The position is being read.
  final bool locating;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final origin = ref.watch(exploreProvider.select((s) => s.origin));
    final state = ref.watch(mapSearchProvider);
    final notifier = ref.read(mapSearchProvider.notifier);
    final selected = state.selected;

    final pins = [
      for (final marker in state.markers)
        MapPin(
          id: marker.id,
          point: (latitude: marker.latitude, longitude: marker.longitude),
          label: markerLabel(l10n, marker),
          tone: markerTone(marker.availability),
          semanticLabel: l10n.mapPinSemantics(
            marker.name,
            _price(l10n, marker),
            availabilityName(l10n, marker.availability),
          ),
        ),
    ];

    return ClipRRect(
      borderRadius: AppRadius.cardAll,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ref
              .watch(markerMapViewProvider)
              .build(
                center: (
                  latitude: origin.latitude,
                  longitude: origin.longitude,
                ),
                zoom: 14,
                pins: pins,
                selectedId: state.selectedId,
                onIdle: notifier.cameraIdle,
                onPinTap: notifier.select,
                onMapTap: notifier.clearSelection,
                bottomPadding: bottomInset,
              ),
          PositionedDirectional(
            top: AppSpace.sm,
            start: AppSpace.sm,
            end: AppSpace.sm,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _Legend(),
                if (_status(context, state, notifier) case final status?) ...[
                  const Gap.sm(),
                  status,
                ],
              ],
            ),
          ),
          if (selected == null && onUseMyLocation != null)
            PositionedDirectional(
              end: AppSpace.sm,
              bottom: AppSpace.sm + bottomInset,
              child: _UseMyLocation(
                locating: locating,
                onPressed: onUseMyLocation!,
              ),
            ),
          if (selected != null)
            PositionedDirectional(
              start: AppSpace.sm,
              end: AppSpace.sm,
              bottom: AppSpace.sm + bottomInset,
              child: MarkerCard(
                marker: selected,
                onClose: notifier.clearSelection,
              ),
            ),
        ],
      ),
    );
  }

  /// One line about the search: working, zoom in, nothing here, more than
  /// shown, or failed with "Try again".
  static Widget? _status(
    BuildContext context,
    MapSearchState state,
    MapSearchNotifier notifier,
  ) {
    final l10n = context.l10n;
    final failure = state.failure;
    if (state.tooWide) {
      return _Notice(icon: Icons.zoom_in, message: l10n.mapZoomIn);
    }
    if (failure != null) {
      return _Notice(
        icon: Icons.cloud_off_outlined,
        message: l10n.describe(failure),
        action: TextAction(
          label: l10n.actionTryAgain,
          onPressed: notifier.retry,
        ),
      );
    }
    if (state.isLoading) {
      return _Notice(message: l10n.mapSearching, busy: true);
    }
    if (state.isEmpty) {
      return _Notice(
        icon: Icons.local_parking_outlined,
        message: l10n.mapEmpty,
      );
    }
    if (state.truncated) {
      return _Notice(
        icon: Icons.zoom_in,
        message: l10n.mapTruncated(state.markers.length),
      );
    }
    return null;
  }
}

class _Notice extends StatelessWidget {
  const _Notice({
    required this.message,
    this.icon,
    this.busy = false,
    this.action,
  });

  final String message;
  final IconData? icon;
  final bool busy;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final text = context.text;
    return Semantics(
      liveRegion: true,
      child: Material(
        color: colors.surface,
        elevation: AppShadows.dropdownElevation,
        shadowColor: colors.shadow,
        borderRadius: AppRadius.controlAll,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(
            AppSpace.md,
            AppSpace.sm,
            AppSpace.sm,
            AppSpace.sm,
          ),
          child: Row(
            children: [
              if (busy)
                const SizedBox.square(
                  dimension: AppSize.spinnerSmall,
                  child: CircularProgressIndicator(
                    strokeWidth: AppSize.focusBorderWidth,
                  ),
                )
              else if (icon case final icon?)
                Icon(icon, size: AppSize.iconSmall, color: colors.primary),
              const Gap.sm(),
              Expanded(child: Text(message, style: text.bodySmall)),
              ?action,
            ],
          ),
        ),
      ),
    );
  }
}

/// A small round button on the map that centres it on the phone.
class _UseMyLocation extends StatelessWidget {
  const _UseMyLocation({required this.locating, required this.onPressed});

  final bool locating;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    return Material(
      color: colors.surface,
      elevation: AppShadows.dropdownElevation,
      shadowColor: colors.shadow,
      shape: const CircleBorder(),
      child: IconButton(
        tooltip: l10n.exploreUseMyLocation,
        onPressed: locating ? null : onPressed,
        color: colors.primary,
        icon: locating
            ? SizedBox.square(
                dimension: AppSize.spinnerSmall,
                child: CircularProgressIndicator(
                  strokeWidth: AppSize.focusBorderWidth,
                  semanticsLabel: l10n.exploreLocating,
                ),
              )
            : const Icon(Icons.my_location),
      ),
    );
  }
}

/// What the pin colours mean, as words beside each colour.
class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final text = context.text;
    return Semantics(
      container: true,
      label: l10n.mapLegend,
      child: Material(
        color: colors.surface,
        elevation: AppShadows.dropdownElevation,
        shadowColor: colors.shadow,
        borderRadius: AppRadius.pillAll,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.md,
            vertical: AppSpace.xs,
          ),
          child: Wrap(
            spacing: AppSpace.md,
            runSpacing: AppSpace.xs,
            children: [
              for (final availability in MarkerAvailability.values)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: AppSize.legendDot,
                      height: AppSize.legendDot,
                      decoration: BoxDecoration(
                        color: colors.tone(markerTone(availability)).container,
                        border: Border.all(
                          color: colors.tone(markerTone(availability)).solid,
                          width: AppSize.focusBorderWidth,
                        ),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: AppSpace.xs),
                    Text(
                      availabilityName(l10n, availability),
                      style: text.bodySmall,
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A tapped pin's facility: name, price, rating and free spaces, with
/// "View" to its page.
class MarkerCard extends StatelessWidget {
  const MarkerCard({required this.marker, required this.onClose, super.key});

  final ParkingLotMarker marker;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final text = context.text;
    final rate = marker.fromHourlyRate;
    final rating = marker.rating;
    final spaces = marker.spacesLeft;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  marker.name,
                  style: text.h3,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              IconButton(
                tooltip: l10n.mapCardClose,
                onPressed: onClose,
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          Text(
            rate == null
                ? l10n.priceDailyOnly
                : l10n.priceFromPerHour(formatMoney(rate, compact: true)),
            style: text.price,
          ),
          const Gap.sm(),
          Wrap(
            spacing: AppSpace.sm,
            runSpacing: AppSpace.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              StatusChip(
                tone: markerTone(marker.availability),
                icon: Icons.local_parking,
                label: spaces == null
                    ? availabilityName(l10n, marker.availability)
                    : l10n.exploreSpacesFree(spaces),
              ),
              if (rating != null)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.star_rounded,
                      size: AppSize.ratingStarSmall,
                      color: colors.warning.solid,
                    ),
                    const SizedBox(width: AppSpace.xs),
                    Text(
                      l10n.ratingSummary(rating, marker.ratingCount),
                      style: text.bodySmall.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                )
              else
                Text(
                  l10n.mapNoRatings,
                  style: text.bodySmall.copyWith(color: colors.textSecondary),
                ),
            ],
          ),
          const Gap.md(),
          PrimaryButton(
            label: l10n.mapCardView,
            onPressed: () => context.push(Routes.parkingLot(marker.id)),
          ),
        ],
      ),
    );
  }
}
