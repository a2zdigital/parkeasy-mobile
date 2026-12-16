import 'dart:async';

import 'package:app/app/routes.dart';
import 'package:app/core/config/app_config.dart';
import 'package:app/core/location/location_service.dart';
import 'package:app/core/maps/location_picker.dart';
import 'package:app/core/motion/motion.dart';
import 'package:app/core/providers.dart';
import 'package:app/core/theme/app_colors.dart';
import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/widgets/api_error_text.dart';
import 'package:app/core/widgets/app_banner.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:app/core/widgets/app_card.dart';
import 'package:app/core/widgets/app_filter_chip.dart';
import 'package:app/core/widgets/app_scaffold.dart';
import 'package:app/core/widgets/app_segmented_control.dart';
import 'package:app/core/widgets/app_text_field.dart';
import 'package:app/core/widgets/state_views.dart';
import 'package:app/features/auth/state/session_controller.dart';
import 'package:app/features/auth/state/session_state.dart';
import 'package:app/features/booking/state/active_bookings_notifier.dart';
import 'package:app/features/booking/ui/active_booking_card.dart';
import 'package:app/features/search/data/models/location_suggestion.dart';
import 'package:app/features/search/state/explore_notifier.dart';
import 'package:app/features/search/state/map_search_notifier.dart';
import 'package:app/features/search/state/place_search_notifier.dart';
import 'package:app/features/search/ui/explore_map.dart';
import 'package:app/features/search/ui/facility_card.dart';
import 'package:app/features/search/ui/location_primer_sheet.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class ExploreScreen extends ConsumerStatefulWidget {
  const ExploreScreen({super.key});

  @override
  ConsumerState<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends ConsumerState<ExploreScreen> {
  late final TextEditingController _locationController;
  bool _locating = false;

  /// The map opens on the phone's position: asked once, the first time
  /// the map is shown, after a short explanation when the permission is
  /// not decided yet. Refused, or "Not now", it stays on the default place.
  bool _askedForLocation = false;

  /// Suggestions follow the typing, after a short pause so each keystroke
  /// does not become a Google Places request.
  Timer? _suggestTimer;
  static const _suggestDelay = Duration(milliseconds: 400);
  static const _suggestMinLength = 3;

  void _onQueryChanged(String query) {
    final notifier = ref.read(placeSearchProvider.notifier);
    _suggestTimer?.cancel();
    if (query.trim().isEmpty) {
      notifier.clear();
    } else {
      notifier.updateQuery(query);
      if (query.trim().length >= _suggestMinLength) {
        _suggestTimer = Timer(_suggestDelay, () {
          if (mounted) notifier.search(query);
        });
      }
    }
    setState(() {});
  }

  /// The search icon or the keyboard's search key: right away.
  void _searchNow(String query) {
    _suggestTimer?.cancel();
    ref.read(placeSearchProvider.notifier).search(query);
  }

  LocationFailure? _locationFailure;

  /// Searches around the phone's position. Asks for location permission
  /// the first time; place search stays available if it is refused.
  Future<void> _useMyLocation() async {
    final label = context.l10n.exploreMyLocation;
    setState(() {
      _locating = true;
      _locationFailure = null;
    });
    try {
      final position = await ref.read(locationServiceProvider).current();
      if (!mounted) return;
      _locationController.clear();
      ref.read(placeSearchProvider.notifier).clear();
      setState(() => _locating = false);
      await ref
          .read(exploreProvider.notifier)
          .selectOrigin(
            SearchOrigin(
              latitude: position.latitude,
              longitude: position.longitude,
              label: label,
            ),
          );
    } on LocationException catch (error) {
      if (mounted) {
        setState(() {
          _locating = false;
          _locationFailure = error.failure;
        });
      }
    }
  }

  /// The first time the map shows: explains before the phone's prompt
  /// when the permission is undecided. Already allowed, it goes straight
  /// to the position; turned off for good, the banner with "Open settings"
  /// explains. "Not now" is remembered while the app is open.
  Future<void> _openOnMyLocation() async {
    if (ref.read(locationPrimerDeclinedProvider)) return;
    final access = await ref.read(locationServiceProvider).access();
    if (!mounted) return;
    if (access == LocationAccess.undecided) {
      final allow = await showLocationPrimerSheet(context);
      if (!mounted) return;
      if (!allow) {
        ref.read(locationPrimerDeclinedProvider.notifier).state = true;
        return;
      }
    }
    await _useMyLocation();
  }

  @override
  void initState() {
    super.initState();
    _locationController = TextEditingController();
  }

  @override
  void dispose() {
    _suggestTimer?.cancel();
    _locationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = ref.watch(exploreProvider);
    final notifier = ref.read(exploreProvider.notifier);
    final placeState = ref.watch(placeSearchProvider);
    final placeNotifier = ref.read(placeSearchProvider.notifier);
    final config = ref.watch(appConfigProvider);
    final failure = state.failure;
    final canMap = ref.watch(mapsAvailableProvider).valueOrNull ?? false;
    // The map when this build can draw one; the list is one tap away, and
    // the only view without a Maps key.
    final showMap = ref.watch(exploreOnMapProvider);
    final onMap = canMap && showMap;
    if (onMap && !_askedForLocation) {
      _askedForLocation = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openOnMyLocation();
      });
    }
    final signedIn = ref.watch(sessionControllerProvider) is SignedIn;
    // While the active booking card is pinned at the bottom, the list and
    // the map keep that room free so the card hides nothing.
    final cardReserve = signedIn && ref.watch(activeBookingsProvider).isNotEmpty
        ? AppSize.activeBookingCardReserve
        : 0.0;
    // Guests have no name to greet.
    final firstName = switch (ref.watch(sessionControllerProvider)) {
      SignedIn(:final user) => user.name?.trim().split(RegExp(r'\s+')).first,
      _ => null,
    };

    final Widget results;
    if (state.isLoading) {
      results = const _Loading();
    } else if (failure != null) {
      results = SingleChildScrollView(
        child: ErrorState(failure: failure, onRetry: notifier.load),
      );
    } else if (state.isEmpty) {
      results = SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: EmptyState(
          icon: Icons.local_parking_outlined,
          title: state.vehicleType == null
              ? l10n.exploreEmptyTitle
              : l10n.exploreNoMatchingTitle,
          body: state.vehicleType == null
              ? l10n.exploreEmptyBody
              : l10n.exploreNoMatchingBody,
          // A way out of an empty result: every vehicle, then a wider area.
          action: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (state.vehicleType != null)
                SecondaryButton(
                  label: l10n.exploreShowAllVehicles,
                  onPressed: () => notifier.selectVehicleType(null),
                ),
              if (state.vehicleType != null && notifier.widerRadiusKm != null)
                const Gap.sm(),
              if (notifier.widerRadiusKm != null)
                SecondaryButton(
                  label: l10n.exploreWidenArea(notifier.widerRadiusKm!.round()),
                  onPressed: notifier.widenArea,
                ),
            ],
          ),
        ),
      );
    } else {
      results = _Results(
        state: state,
        notifier: notifier,
        bottomInset: cardReserve,
      );
    }

    return AppScaffold(
      title: l10n.exploreTitle,
      greeting: firstName == null ? null : l10n.exploreGreeting(firstName),
      scrollable: false,
      headerOverlap: AppSize.controlOverlap,
      // The search takes the height it needs, up to half; the results get
      // all the rest. (As two flexible halves, whatever the search did not
      // use was left empty under the results.)
      // The customer's active booking stays pinned over the map or list,
      // above the tab bar, like a live order bar.
      body: Stack(
        children: [
          Positioned.fill(
            child: LayoutBuilder(
              builder: (context, room) => Column(
                children: [
                  ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: room.maxHeight / 2),
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Gap.md(),
                          AppTextField(
                            label: l10n.exploreLocationLabel,
                            showLabel: false,
                            floating: true,
                            controller: _locationController,
                            hintText: l10n.exploreLocationHint,
                            helperText: _locationController.text.isEmpty
                                ? null
                                : l10n.exploreLocationHelper,
                            reserveMessageLine: false,
                            errorText: placeState.isInvalidQuery
                                ? l10n.exploreLocationRequired
                                : null,
                            prefixIcon: Icon(
                              Icons.place_outlined,
                              size: AppSize.iconSmall,
                              color: context.colors.textSecondary,
                            ),
                            suffixIcon: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (_locationController.text.isNotEmpty)
                                  IconButton(
                                    tooltip: l10n.exploreLocationClear,
                                    onPressed: () {
                                      _suggestTimer?.cancel();
                                      _locationController.clear();
                                      placeNotifier.clear();
                                      setState(() {});
                                    },
                                    icon: const Icon(Icons.clear),
                                  ),
                                // Search around the phone: asked only when tapped.
                                IconButton(
                                  tooltip: l10n.exploreUseMyLocation,
                                  onPressed: _locating ? null : _useMyLocation,
                                  color: context.colors.primary,
                                  icon: _locating
                                      ? SizedBox.square(
                                          dimension: AppSize.spinner,
                                          child: CircularProgressIndicator(
                                            strokeWidth:
                                                AppSize.focusBorderWidth,
                                            semanticsLabel:
                                                l10n.exploreLocating,
                                          ),
                                        )
                                      : const Icon(Icons.my_location),
                                ),
                                IconButton(
                                  tooltip: l10n.exploreSearchLocation,
                                  onPressed: placeState.isLoading
                                      ? null
                                      : () => _searchNow(
                                          _locationController.text,
                                        ),
                                  icon: placeState.isLoading
                                      ? SizedBox.square(
                                          dimension: AppSize.spinner,
                                          child: CircularProgressIndicator(
                                            strokeWidth:
                                                AppSize.focusBorderWidth,
                                            semanticsLabel:
                                                l10n.exploreSearchingLocations,
                                          ),
                                        )
                                      : const Icon(Icons.search),
                                ),
                              ],
                            ),
                            keyboardType: TextInputType.streetAddress,
                            textCapitalization: TextCapitalization.words,
                            textInputAction: TextInputAction.search,
                            onChanged: _onQueryChanged,
                            onSubmitted: _searchNow,
                          ),
                          const Gap.md(),
                          if (canMap) ...[
                            AppSegmentedControl<bool>(
                              segments: [
                                (true, l10n.exploreViewMap),
                                (false, l10n.exploreViewList),
                              ],
                              selected: showMap,
                              onChanged: (map) =>
                                  ref
                                          .read(exploreOnMapProvider.notifier)
                                          .state =
                                      map,
                            ),
                            const Gap.md(),
                          ],
                          if (_locationFailure case final failure?)
                            AppBanner(
                              tone: StatusTone.warning,
                              message: switch (failure) {
                                LocationFailure.serviceOff =>
                                  l10n.locationServiceOff,
                                LocationFailure.denied => l10n.locationDenied,
                                LocationFailure.deniedForever =>
                                  l10n.locationDeniedForever,
                                LocationFailure.unavailable =>
                                  l10n.locationUnavailable,
                              },
                            ),
                          if (_locationFailure == LocationFailure.deniedForever)
                            TextAction(
                              label: l10n.locationOpenSettings,
                              onPressed: () => ref
                                  .read(locationServiceProvider)
                                  .openSettings(),
                            ),
                          if (state.origin.latitude !=
                                  config.searchOrigin.latitude ||
                              state.origin.longitude !=
                                  config.searchOrigin.longitude)
                            Align(
                              alignment: AlignmentDirectional.centerEnd,
                              child: TextAction(
                                label: l10n.exploreUseDefaultLocation,
                                onPressed: () {
                                  _locationController.clear();
                                  placeNotifier.clear();
                                  setState(() {});
                                  notifier.useDefaultOrigin();
                                },
                              ),
                            ),
                          // One scrolling row of vehicle types, "All vehicles" first.
                          // The time is chosen on the facility (Choose time).
                          if (state.vehicleTypes.isNotEmpty &&
                              !placeState.hasSearched)
                            // The row fades out at the right edge, so a cut-off chip
                            // reads as "scroll for more" rather than a mistake.
                            ShaderMask(
                              blendMode: BlendMode.dstIn,
                              shaderCallback: AppMasks.fadeAtEnd.createShader,
                              child: SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                padding: const EdgeInsetsDirectional.only(
                                  end: AppSpace.xl,
                                ),
                                child: Row(
                                  children: [
                                    ...[
                                      AppFilterChip(
                                        label: l10n.exploreAllVehicles,
                                        isSelected: state.vehicleType == null,
                                        onPressed: () =>
                                            notifier.selectVehicleType(null),
                                      ),
                                      for (final type
                                          in state.vehicleTypes) ...[
                                        const Gap.sm(),
                                        AppFilterChip(
                                          label: type.name,
                                          isSelected:
                                              state.vehicleType == type.code,
                                          onPressed: () => notifier
                                              .selectVehicleType(type.code),
                                        ),
                                      ],
                                    ],
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  Expanded(
                    child: placeState.hasSearched
                        ? _LocationSearchResults(
                            state: placeState,
                            onRetry: () =>
                                placeNotifier.search(placeState.query),
                            onSelected: (suggestion) {
                              _suggestTimer?.cancel();
                              _locationController.text = suggestion.name;
                              placeNotifier.clear();
                              setState(() {});
                              notifier.selectOrigin(
                                SearchOrigin(
                                  latitude: suggestion.latitude,
                                  longitude: suggestion.longitude,
                                  label: suggestion.name,
                                ),
                              );
                            },
                          )
                        : onMap
                        ? Padding(
                            padding: const EdgeInsets.only(bottom: AppSpace.md),
                            child: ExploreMap(
                              bottomInset: cardReserve,
                              locating: _locating,
                              onUseMyLocation: _useMyLocation,
                            ),
                          )
                        : RefreshIndicator(
                            onRefresh: notifier.load,
                            child: results,
                          ),
                  ),
                ],
              ),
            ),
          ),
          if (signedIn)
            const Positioned(
              left: 0,
              right: 0,
              bottom: AppSpace.md,
              child: ActiveBookingCard(),
            ),
        ],
      ),
    );
  }
}

class _LocationSearchResults extends StatelessWidget {
  const _LocationSearchResults({
    required this.state,
    required this.onRetry,
    required this.onSelected,
  });

  final PlaceSearchState state;
  final VoidCallback onRetry;
  final ValueChanged<LocationSuggestion> onSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    final colors = context.colors;
    final text = context.text;
    final failure = state.failure;
    if (failure != null) {
      return SingleChildScrollView(
        child: ErrorState(failure: failure, onRetry: onRetry),
      );
    }

    // One panel right under the search box, like a dropdown: a row while
    // searching, then the places Google Maps suggests.
    final Widget body;
    if (state.isLoading) {
      body = Padding(
        padding: const EdgeInsets.all(AppSpace.lg),
        child: Row(
          children: [
            SizedBox.square(
              dimension: AppSize.spinner,
              child: CircularProgressIndicator(
                strokeWidth: AppSize.focusBorderWidth,
                semanticsLabel: l10n.exploreSearchingLocations,
              ),
            ),
            const Gap.md(),
            Text(
              l10n.exploreSearchingLocations,
              style: text.bodySmall.copyWith(color: colors.textSecondary),
            ),
          ],
        ),
      );
    } else if (state.isInvalidQuery) {
      body = Padding(
        padding: const EdgeInsets.all(AppSpace.lg),
        child: Text(l10n.exploreLocationRequired, style: text.bodySmall),
      );
    } else if (state.suggestions.isEmpty) {
      body = Padding(
        padding: const EdgeInsets.all(AppSpace.lg),
        child: Text(l10n.exploreLocationNoResults, style: text.bodySmall),
      );
    } else {
      body = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (index, suggestion) in state.suggestions.indexed) ...[
            if (index > 0)
              Divider(height: AppSize.borderWidth, color: colors.border),
            InkWell(
              onTap: () => onSelected(suggestion),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpace.lg,
                  vertical: AppSpace.md,
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.place_outlined,
                      size: AppSize.iconSmall,
                      color: colors.primary,
                    ),
                    const Gap.md(),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            suggestion.name,
                            style: text.body.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            suggestion.address,
                            style: text.bodySmall.copyWith(
                              color: colors.textSecondary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          Divider(height: AppSize.borderWidth, color: colors.border),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.lg,
              vertical: AppSpace.sm,
            ),
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Text(
                l10n.exploreGoogleMapsAttribution,
                style: text.bodySmall.copyWith(color: colors.textSecondary),
              ),
            ),
          ),
        ],
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.only(top: AppSpace.xs, bottom: AppSpace.xl),
      child: Material(
        color: colors.surface,
        elevation: AppShadows.dropdownElevation,
        shadowColor: colors.shadow,
        borderRadius: AppRadius.controlAll,
        clipBehavior: Clip.antiAlias,
        child: body,
      ),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => ListView.separated(
    physics: const NeverScrollableScrollPhysics(),
    itemCount: 4,
    separatorBuilder: (_, _) => const Gap.md(),
    itemBuilder: (_, _) => const SkeletonCard(),
  );
}

class _Results extends StatelessWidget {
  const _Results({
    required this.state,
    required this.notifier,
    this.bottomInset = 0,
  });

  /// Extra room after the last item, kept clear of the active booking card.
  final double bottomInset;
  final ExploreState state;
  final ExploreNotifier notifier;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final loadMoreFailure = state.loadMoreFailure;

    return NotificationListener<ScrollNotification>(
      onNotification: (scroll) {
        // Fetch the next page shortly before the end is reached.
        if (scroll.metrics.extentAfter < AppSize.touchTarget * 6 &&
            loadMoreFailure == null) {
          notifier.loadMore();
        }
        return false;
      },
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.only(bottom: AppSpace.xl + bottomInset),
        itemCount: state.items.length + 2,
        separatorBuilder: (_, index) =>
            index == 0 ? const Gap.sm() : const Gap.md(),
        itemBuilder: (context, index) {
          // What the list shows, and in which order.
          if (index == 0) {
            return Padding(
              padding: const EdgeInsets.only(top: AppSpace.md),
              child: Text(
                state.hasMore
                    ? l10n.exploreResultsMore(state.items.length)
                    : l10n.exploreResultsCount(state.items.length),
                style: context.text.bodySmall.copyWith(
                  color: context.colors.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            );
          }
          index -= 1;
          if (index < state.items.length) {
            final lot = state.items[index];
            final card = FacilityCard(
              lot: lot,
              vehicleType: state.vehicleType,
              onTap: () => context.push(Routes.parkingLot(lot.id)),
            );
            return index < 8
                ? FadeSlideIn(key: ValueKey(lot.id), index: index, child: card)
                : card;
          }

          if (state.isLoadingMore) {
            return const Padding(
              padding: EdgeInsets.all(AppSpace.lg),
              child: Center(
                child: SizedBox.square(
                  dimension: AppSize.spinner,
                  child: CircularProgressIndicator(
                    strokeWidth: AppSize.focusBorderWidth,
                  ),
                ),
              ),
            );
          }
          if (loadMoreFailure != null) {
            return Column(
              children: [
                Text(
                  '${l10n.exploreLoadMoreFailed} ${l10n.describe(loadMoreFailure)}',
                  style: context.text.bodySmall.copyWith(
                    color: context.colors.textSecondary,
                  ),
                  textAlign: TextAlign.center,
                ),
                TextAction(
                  label: l10n.actionTryAgain,
                  onPressed: state.hasMore ? notifier.loadMore : notifier.load,
                ),
              ],
            );
          }
          return const SizedBox.shrink();
        },
      ),
    );
  }
}
