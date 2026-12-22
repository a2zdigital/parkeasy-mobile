import 'package:app/app/routes.dart';
import 'package:app/core/api/api_error_code.dart';
import 'package:app/core/api/api_exception.dart';
import 'package:app/core/location/location_service.dart';
import 'package:app/core/maps/location_picker.dart';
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
import 'package:app/core/widgets/app_text_field.dart';
import 'package:app/core/widgets/state_views.dart';
import 'package:app/core/widgets/submit_error_banner.dart';
import 'package:app/features/owner/data/models/approval_status.dart';
import 'package:app/features/owner/data/models/control_type.dart';
import 'package:app/features/owner/data/models/owner_parking_lot.dart';
import 'package:app/features/owner/data/models/parking_lot_input.dart';
import 'package:app/features/owner/data/models/parking_lot_options.dart';
import 'package:app/features/owner/data/owner_repository.dart';
import 'package:app/features/owner/state/owner_facility_notifier.dart';
import 'package:app/features/owner/state/owner_lists.dart';
import 'package:app/features/owner/ui/owner_common.dart';
import 'package:app/features/owner/ui/photo_capture.dart';
import 'package:app/features/parking_lot/data/models/booking_mode.dart';
import 'package:app/features/search/data/search_repository.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Creates a facility, or edits the details of one. With [facilityId]
/// null it creates a draft and moves on to setting it up.
class FacilityFormScreen extends ConsumerWidget {
  const FacilityFormScreen({this.facilityId, super.key});

  final String? facilityId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final id = facilityId;
    final title = id == null ? l10n.facilityNewTitle : l10n.facilityEditTitle;
    final options = ref.watch(facilityOptionsProvider);
    final existing = id == null ? null : ref.watch(ownerFacilityProvider(id));

    Widget failed(Object error, VoidCallback retry) {
      final failure = error is ApiException
          ? error
          : const ApiException(code: ApiErrorCode.unknown);
      return AppScaffold(
        title: title,
        body: Center(
          child: ErrorState(
            failure: failure,
            message: ownerAccessText(l10n, failure),
            onRetry: retry,
          ),
        ),
      );
    }

    final loading = AppScaffold(
      title: title,
      body: const Column(children: [Gap.lg(), SkeletonCard()]),
    );

    if (options.hasError) {
      return failed(
        options.error!,
        () => ref.invalidate(facilityOptionsProvider),
      );
    }
    if (existing != null && existing.hasError) {
      return failed(
        existing.error!,
        () => ref.invalidate(ownerFacilityProvider(id!)),
      );
    }
    final loadedOptions = options.valueOrNull;
    final facility = existing?.valueOrNull?.facility;
    if (loadedOptions == null || (id != null && facility == null)) {
      return loading;
    }

    return _Form(title: title, options: loadedOptions, facility: facility);
  }
}

class _Form extends ConsumerStatefulWidget {
  const _Form({required this.title, required this.options, this.facility});

  final String title;
  final ParkingLotOptions options;
  final OwnerParkingLot? facility;

  @override
  ConsumerState<_Form> createState() => _FormState();
}

/// Where the pincode lookup stands.
enum _Lookup { none, looking, found, notFound, unavailable }

/// A PIN code: 6 digits, not starting with 0.
final _pincodeFormat = RegExp(r'^[1-9]\d{5}$');

class _FormState extends ConsumerState<_Form> {
  // Field keys are the API's field names, so its validation errors land
  // on the right field without a translation table.
  late final Map<String, TextEditingController> _text;
  late BookingMode _mode;
  late bool _online;
  late bool _onsite;
  late Set<String> _amenities;

  /// Who controls the place; asked when creating, fixed once approved.
  ControlType? _control;

  /// The state, chosen from the API's list (or filled from the pincode).
  String? _state;

  /// The pincode's places, for the city list; empty without a lookup.
  List<String> _cities = const [];

  /// The city chosen from [_cities]; null for "Other", typed in the field.
  String? _cityChoice;
  _Lookup _lookup = _Lookup.none;
  String? _lookedUp;

  /// The confirmed pin; required to save.
  double? _latitude;
  double? _longitude;
  bool _findingArea = false;

  Map<String, String> _errors = const {};
  ApiException? _failure;
  bool _saving = false;

  bool get _isNew => widget.facility == null;

  /// The API accepts a change of control type until approval.
  bool get _controlEditable =>
      widget.facility?.approvalStatus != ApprovalStatus.approved;

  @override
  void initState() {
    super.initState();
    final lot = widget.facility?.lot;
    _text = {
      'name': TextEditingController(text: lot?.name),
      'description': TextEditingController(text: lot?.description),
      'address_line': TextEditingController(text: lot?.addressLine),
      'city': TextEditingController(text: lot?.city),
      'postal_code': TextEditingController(text: lot?.postalCode),
    };
    _mode = lot?.bookingMode ?? widget.options.defaultBookingMode;
    _online = lot?.acceptsOnlinePayment ?? true;
    _onsite = lot?.acceptsOnsitePayment ?? true;
    _amenities = {...?lot?.amenities.map((amenity) => amenity.code)};
    _state = lot?.state;
    _control = widget.facility?.controlType;
    _latitude = lot?.latitude;
    _longitude = lot?.longitude;
    final pincode = lot?.postalCode;
    if (pincode != null && _pincodeFormat.hasMatch(pincode)) {
      // The saved city stays chosen if the pincode still lists it.
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _lookUp(pincode, keepCity: true),
      );
    }
  }

  @override
  void dispose() {
    for (final controller in _text.values) {
      controller.dispose();
    }
    super.dispose();
  }

  String _value(String key) => _text[key]!.text.trim();

  String get _city => _cityChoice ?? _value('city');

  void _clearError(String key) {
    if (_errors.containsKey(key)) {
      setState(() => _errors = {..._errors}..remove(key));
    }
  }

  /// Fills the state and the city list from the pincode.
  Future<void> _lookUp(String pincode, {bool keepCity = false}) async {
    if (_lookedUp == pincode && _lookup != _Lookup.unavailable) return;
    setState(() {
      _lookup = _Lookup.looking;
      _lookedUp = pincode;
    });
    try {
      final details = await ref.read(ownerRepositoryProvider).pincode(pincode);
      if (!mounted || _value('postal_code') != pincode) return;
      final saved = _value('city');
      setState(() {
        _lookup = _Lookup.found;
        _cities = details.cities;
        if (details.state case final state?) _state = state;
        _cityChoice = keepCity
            ? (details.cities.contains(saved) ? saved : null)
            : details.cities.firstOrNull;
        _errors = {..._errors}
          ..remove('state')
          ..remove('city')
          ..remove('postal_code');
      });
    } on ApiException catch (failure) {
      if (!mounted || _value('postal_code') != pincode) return;
      setState(() {
        _cities = const [];
        _cityChoice = null;
        _lookup = failure.code == ApiErrorCode.pincodeNotFound
            ? _Lookup.notFound
            : _Lookup.unavailable;
      });
    }
  }

  void _pincodeChanged(String value) {
    _clearError('postal_code');
    final pincode = value.trim();
    if (_pincodeFormat.hasMatch(pincode)) {
      _lookUp(pincode);
    } else if (_lookup != _Lookup.none) {
      setState(() {
        _lookup = _Lookup.none;
        _lookedUp = null;
        _cities = const [];
        _cityChoice = null;
      });
    }
  }

  /// Where the map opens when there is no pin yet: the pincode's area from
  /// the place search, else the phone's location, else the default point.
  Future<MapPoint> _areaCentre() async {
    if (await _placeOfAddress() case final place?) return place;
    try {
      final position = await ref.read(locationServiceProvider).current();
      return (latitude: position.latitude, longitude: position.longitude);
    } on LocationException {
      final origin = ref.read(appConfigProvider).searchOrigin;
      return (latitude: origin.latitude, longitude: origin.longitude);
    }
  }

  /// The place search's best match for the PIN code's area, or null.
  Future<MapPoint?> _placeOfAddress() async {
    final query = [
      _city,
      _value('postal_code'),
    ].where((part) => part.isNotEmpty).join(' ');
    if (query.isEmpty) return null;
    try {
      final matches = await ref
          .read(searchRepositoryProvider)
          .searchLocations(query);
      final first = matches.firstOrNull;
      return first == null
          ? null
          : (latitude: first.latitude, longitude: first.longitude);
    } on ApiException {
      return null;
    }
  }

  Future<void> _pin() async {
    final latitude = _latitude;
    final longitude = _longitude;
    final known = latitude != null && longitude != null;
    final MapPoint start;
    if (known) {
      start = (latitude: latitude, longitude: longitude);
    } else {
      setState(() => _findingArea = true);
      start = await _areaCentre();
      if (!mounted) return;
      setState(() => _findingArea = false);
    }
    final picked = await pickLocationOnMap(
      context,
      start: start,
      startIsKnown: known,
    );
    if (picked == null || !mounted) return;
    setState(() {
      // Six decimals is about 10 cm: enough for an entrance.
      _latitude = double.parse(picked.latitude.toStringAsFixed(6));
      _longitude = double.parse(picked.longitude.toStringAsFixed(6));
      _errors = {..._errors}
        ..remove('location')
        ..remove('latitude')
        ..remove('longitude');
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    final l10n = context.l10n;

    // A new facility needs a point to be created; the address's place is
    // used when the owner has not pinned it, and the set-up's Location
    // step refines it on the map.
    if (_isNew &&
        (_latitude == null || _longitude == null) &&
        _pincodeFormat.hasMatch(_value('postal_code'))) {
      setState(() => _findingArea = true);
      final place = await _placeOfAddress();
      if (!mounted) return;
      setState(() {
        _findingArea = false;
        if (place != null) {
          _latitude = double.parse(place.latitude.toStringAsFixed(6));
          _longitude = double.parse(place.longitude.toStringAsFixed(6));
        }
      });
    }

    final errors = <String, String>{
      for (final key in ['name', 'address_line'])
        if (_value(key).isEmpty) key: l10n.facilityRequired,
      if (!_pincodeFormat.hasMatch(_value('postal_code')))
        'postal_code': l10n.facilityPincodeInvalid,
      if (_state == null) 'state': l10n.facilityRequired,
      if (_city.isEmpty) 'city': l10n.facilityRequired,
      if (_latitude == null || _longitude == null)
        'location': l10n.facilityLocationRequired,
    };
    if (_isNew && _control == null) {
      errors['control_type'] = l10n.facilityControlRequired;
    }
    if (!_online && !_onsite) {
      errors['payments'] = l10n.facilityPaymentRequired;
    }
    if (errors.isNotEmpty) {
      setState(() {
        _errors = errors;
        _failure = null;
      });
      return;
    }

    final input = ParkingLotInput(
      name: _value('name'),
      description: _value('description').isEmpty ? null : _value('description'),
      addressLine: _value('address_line'),
      city: _city,
      state: _state!,
      postalCode: _value('postal_code'),
      latitude: _latitude,
      longitude: _longitude,
      bookingMode: _mode,
      acceptsOnlinePayment: _online,
      acceptsOnsitePayment: _onsite,
      amenities: _amenities.toList(),
      controlType: _controlEditable ? _control : null,
    );

    setState(() {
      _saving = true;
      _errors = const {};
      _failure = null;
    });
    try {
      final existing = widget.facility;
      if (existing == null) {
        final created = await ref
            .read(ownerRepositoryProvider)
            .createFacility(input);
        ref.invalidate(ownerFacilitiesProvider);
        if (mounted) {
          // Replace the form with the new facility's guided set-up.
          // Replace the form with the new facility's guided set-up, which
          // goes straight on to the first step still to do.
          context.pushReplacement(
            Routes.ownerFacilitySetup(created.lot.id, continueNext: true),
          );
        }
      } else {
        await ref
            .read(ownerFacilityProvider(existing.lot.id).notifier)
            .saveDetails(input);
        // Saved: on to the next set-up step (the hub decides which).
        if (mounted) context.pop(true);
      }
    } on ApiException catch (failure) {
      if (!mounted) return;
      final fields = failure.code == ApiErrorCode.validationFailed
          ? failure.fieldErrors
          : const <String, List<String>>{};
      setState(() {
        _saving = false;
        // The API's own messages name the problem precisely; they are
        // shown as given because the app cannot know every rule.
        _errors = {
          for (final entry in fields.entries)
            if (entry.value.isNotEmpty)
              (entry.key == 'latitude' || entry.key == 'longitude'
                      ? 'location'
                      : entry.key):
                  entry.value.first,
        };
        _failure = fields.isEmpty ? failure : null;
      });
    }
  }

  Widget _field(
    String key,
    String label, {
    TextInputType? keyboard,
    TextCapitalization capitalization = TextCapitalization.none,
    String? helper,
    TextInputAction action = TextInputAction.next,
    List<TextInputFormatter>? formatters,
    ValueChanged<String>? onChanged,
  }) => Padding(
    // The field keeps a line under it for a message; without a helper that
    // line is already the gap to the next field.
    padding: EdgeInsets.only(bottom: helper == null ? 0 : AppSpace.md),
    child: AppTextField(
      label: label,
      controller: _text[key],
      enabled: !_saving,
      errorText: _errors[key],
      helperText: helper,
      keyboardType: keyboard,
      textCapitalization: capitalization,
      textInputAction: action,
      inputFormatters: formatters,
      onChanged: (value) {
        _clearError(key);
        onChanged?.call(value);
      },
    ),
  );

  Widget _addressSection(AppLocalizations l10n) {
    final text = context.text;
    final colors = context.colors;
    final states = ref.watch(indianStatesProvider);
    final stateNames = states.valueOrNull ?? const <String>[];
    // A saved state the list does not have stays visible, to be changed.
    final stateItems = [
      ...stateNames,
      if (_state case final state? when !stateNames.contains(state)) state,
    ];
    final String? lookupNote = switch (_lookup) {
      _Lookup.notFound => l10n.errPincodeNotFound,
      _Lookup.unavailable => l10n.errPincodeLookupUnavailable,
      _ => null,
    };
    final otherCity = _cities.isEmpty || _cityChoice == null;
    // The lookup failed: the state and the city are now the owner's to
    // give, so both say so plainly.
    final manual =
        _lookup == _Lookup.notFound || _lookup == _Lookup.unavailable;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _field(
          'address_line',
          l10n.facilityAddress,
          capitalization: TextCapitalization.words,
        ),
        _field(
          'postal_code',
          l10n.facilityPostalCode,
          keyboard: TextInputType.number,
          helper: l10n.facilityPincodeHelp,
          formatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(6),
          ],
          onChanged: _pincodeChanged,
        ),
        if (_lookup == _Lookup.looking) ...[
          Semantics(
            label: l10n.facilityPincodeLooking,
            child: const LinearProgressIndicator(),
          ),
          const Gap.sm(),
        ],
        if (lookupNote != null) ...[
          AppBanner(
            tone: StatusTone.warning,
            icon: Icons.edit_location_alt_outlined,
            message: lookupNote,
          ),
          const Gap.md(),
        ],
        if (states.hasError)
          ErrorState(
            failure: states.error is ApiException
                ? states.error! as ApiException
                : const ApiException(code: ApiErrorCode.unknown),
            onRetry: () => ref.invalidate(indianStatesProvider),
          )
        else
          DropdownButtonFormField<String>(
            key: ValueKey('state-$_state'),
            initialValue: _state,
            isExpanded: true,
            hint: Text(l10n.facilityStateChoose),
            decoration: InputDecoration(
              labelText: l10n.facilityState,
              errorText: _errors['state'],
              helperText: manual && _state == null
                  ? l10n.facilityStateManualHelp
                  : null,
              // Open, not floating, so an empty state reads as a question.
              floatingLabelBehavior: manual && _state == null
                  ? FloatingLabelBehavior.always
                  : null,
            ),
            items: [
              for (final name in stateItems)
                DropdownMenuItem(value: name, child: Text(name)),
            ],
            onChanged: _saving
                ? null
                : (value) => setState(() {
                    _state = value;
                    _errors = {..._errors}..remove('state');
                  }),
          ),
        const Gap.md(),
        if (_cities.isNotEmpty) ...[
          DropdownButtonFormField<String?>(
            key: ValueKey('city-$_lookedUp-$_cityChoice'),
            initialValue: _cityChoice,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: l10n.facilityCity,
              errorText: otherCity ? null : _errors['city'],
            ),
            items: [
              for (final name in _cities)
                DropdownMenuItem<String?>(value: name, child: Text(name)),
              DropdownMenuItem<String?>(child: Text(l10n.facilityCityOther)),
            ],
            onChanged: _saving
                ? null
                : (value) => setState(() {
                    _cityChoice = value;
                    _errors = {..._errors}..remove('city');
                  }),
          ),
          const Gap.md(),
        ],
        if (otherCity)
          _field(
            'city',
            _cities.isEmpty ? l10n.facilityCity : l10n.facilityCityTyped,
            capitalization: TextCapitalization.words,
            action: TextInputAction.done,
            helper: manual ? l10n.facilityCityManualHelp : null,
          ),
        if (_cities.isEmpty && _lookup == _Lookup.none)
          Text(
            l10n.facilityPincodeFirst,
            style: text.bodySmall.copyWith(color: colors.textSecondary),
          ),
      ],
    );
  }

  Widget _locationSection(AppLocalizations l10n) {
    final text = context.text;
    final colors = context.colors;
    final latitude = _latitude;
    final longitude = _longitude;
    final error = _errors['location'];
    final pinned = latitude != null && longitude != null;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            pinned
                ? l10n.facilityLocationPinned(
                    '${latitude.toStringAsFixed(5)}, '
                    '${longitude.toStringAsFixed(5)}',
                  )
                : l10n.facilityLocationNone,
            style: text.body,
          ),
          const Gap.xs(),
          Text(
            _isNew
                ? l10n.facilityLocationLaterHint
                : l10n.facilityLocationPinHint,
            style: text.bodySmall.copyWith(color: colors.textSecondary),
          ),
          if (error != null) ...[
            const Gap.xs(),
            Text(
              error,
              style: text.bodySmall.copyWith(color: colors.danger.solid),
            ),
          ],
          const Gap.md(),
          SecondaryButton(
            label: pinned
                ? l10n.facilityLocationRepin
                : l10n.facilityLocationPin,
            isLoading: _findingArea,
            onPressed: _saving || _findingArea ? null : _pin,
          ),
        ],
      ),
    );
  }

  Widget _controlSection(AppLocalizations l10n) {
    final text = context.text;
    final colors = context.colors;
    final control = _control;
    final error = _errors['control_type'];
    final editable = _controlEditable;
    final hint = switch (control) {
      ControlType.own => l10n.facilityControlOwnHint,
      ControlType.rent => l10n.facilityControlRentHint,
      ControlType.authorised => l10n.facilityControlAuthorisedHint,
      null => null,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: AppSpace.sm,
          runSpacing: AppSpace.sm,
          children: [
            for (final (type, label) in [
              (ControlType.own, l10n.facilityControlOwn),
              (ControlType.rent, l10n.facilityControlRent),
              (ControlType.authorised, l10n.facilityControlAuthorised),
            ])
              AppFilterChip(
                label: label,
                isSelected: control == type,
                onPressed: _saving || !editable
                    ? null
                    : () => setState(() {
                        _control = type;
                        _errors = {..._errors}..remove('control_type');
                      }),
              ),
          ],
        ),
        if (hint != null) ...[
          const Gap.sm(),
          Text(
            hint,
            style: text.bodySmall.copyWith(color: colors.textSecondary),
          ),
        ],
        if (!editable && control != null) ...[
          const Gap.xs(),
          Text(
            l10n.facilityControlLocked,
            style: text.bodySmall.copyWith(color: colors.textSecondary),
          ),
        ],
        if (error != null) ...[
          const Gap.xs(),
          Text(
            error,
            style: text.bodySmall.copyWith(color: colors.danger.solid),
          ),
        ],
        if (editable) ...[
          const Gap.md(),
          AppBanner(tone: StatusTone.info, message: l10n.facilityApprovalRules),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = context.text;
    final colors = context.colors;
    final failure = _failure;
    final paymentError = _errors['payments'];

    return AppScaffold(
      title: widget.title,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Gap.md(),
          if (_isNew) ...[
            Text(
              l10n.facilityNewIntro,
              style: text.bodySmall.copyWith(color: colors.textSecondary),
            ),
            const Gap.md(),
          ],
          SectionHeader(l10n.facilityDetailsSection),
          _field(
            'name',
            l10n.facilityName,
            capitalization: TextCapitalization.words,
          ),
          _field(
            'description',
            l10n.facilityDescription,
            capitalization: TextCapitalization.sentences,
          ),
          if (_controlEditable || _control != null) ...[
            SectionHeader(l10n.facilityControlTitle),
            _controlSection(l10n),
          ],
          SectionHeader(l10n.facilityAddressSection),
          _addressSection(l10n),
          SectionHeader(l10n.facilityLocation),
          _locationSection(l10n),
          SectionHeader(l10n.facilityBookingMode),
          AppBanner(
            tone: StatusTone.info,
            message: l10n.facilityAutoApprovalNote,
          ),
          SectionHeader(l10n.facilityPayments),
          Wrap(
            spacing: AppSpace.sm,
            runSpacing: AppSpace.sm,
            children: [
              AppFilterChip(
                label: l10n.facilityPayOnline,
                isSelected: _online,
                onPressed: _saving
                    ? null
                    : () => setState(() => _online = !_online),
              ),
              AppFilterChip(
                label: l10n.facilityPayOnsite,
                isSelected: _onsite,
                onPressed: _saving
                    ? null
                    : () => setState(() => _onsite = !_onsite),
              ),
            ],
          ),
          if (paymentError != null)
            Text(
              paymentError,
              style: text.bodySmall.copyWith(color: colors.danger.solid),
            ),
          if (widget.options.amenities.isNotEmpty) ...[
            SectionHeader(l10n.lotAmenities),
            Wrap(
              spacing: AppSpace.sm,
              runSpacing: AppSpace.sm,
              children: [
                for (final amenity in widget.options.amenities)
                  AppFilterChip(
                    label: amenity.name,
                    isSelected: _amenities.contains(amenity.code),
                    onPressed: _saving
                        ? null
                        : () => setState(() {
                            if (!_amenities.remove(amenity.code)) {
                              _amenities.add(amenity.code);
                            }
                          }),
                  ),
              ],
            ),
          ],
          if (failure != null) ...[
            const Gap.md(),
            SubmitErrorBanner(message: facilityFailureText(l10n, failure)),
          ],
          const Gap.xl(),
        ],
      ),
      bottom: PrimaryButton(
        label: widget.facility == null
            ? l10n.facilityCreate
            : l10n.facilitySave,
        isLoading: _saving,
        onPressed: _save,
      ),
    );
  }
}

/// The words for a refused change to a facility.
String facilityFailureText(AppLocalizations l10n, ApiException failure) =>
    switch (failure.code) {
      ApiErrorCode.parkingLotIncomplete => l10n.errFacilityIncomplete,
      ApiErrorCode.parkingLotUnderReview ||
      ApiErrorCode.invalidReviewState => l10n.errFacilityUnderReview,
      ApiErrorCode.parkingLotLocationLocked => l10n.errLocationLocked,
      ApiErrorCode.inventoryPoolExists => l10n.errPoolExists,
      ApiErrorCode.invalidRateCombination => l10n.errRateCombination,
      _ =>
        photoRefusalText(l10n, failure) ??
            ownerAccessText(l10n, failure) ??
            l10n.describe(failure),
    };
