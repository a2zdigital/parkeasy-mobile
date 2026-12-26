import 'package:app/app/routes.dart';
import 'package:app/core/api/api_client.dart';
import 'package:app/core/api/api_error_code.dart';
import 'package:app/core/api/api_exception.dart';
import 'package:app/core/providers.dart';
import 'package:app/core/theme/app_colors.dart';
import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/widgets/api_error_text.dart';
import 'package:app/core/widgets/app_banner.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:app/core/widgets/app_card.dart';
import 'package:app/core/widgets/app_list_row.dart';
import 'package:app/core/widgets/app_scaffold.dart';
import 'package:app/core/widgets/app_text_field.dart';
import 'package:app/core/widgets/confirm_dialog.dart';
import 'package:app/core/widgets/state_views.dart';
import 'package:app/core/widgets/status_chip.dart';
import 'package:app/features/auth/state/phone_number.dart';
import 'package:app/features/gate/data/gate_repository.dart';
import 'package:app/features/gate/data/guard_session.dart';
import 'package:app/features/gate/state/gate_mode.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// One of the owner's gate guards.
class GateGuardInfo {
  const GateGuardInfo({
    required this.id,
    required this.guardId,
    required this.name,
    required this.phoneMasked,
    required this.status,
    required this.facilities,
    required this.access,
    required this.onDutySince,
    required this.lastDutyEndedAt,
  });

  factory GateGuardInfo.fromJson(Map<String, dynamic> json) => GateGuardInfo(
    id: json['id'] as String,
    guardId: json['guard_id'] as String? ?? '',
    name: json['name'] as String? ?? '',
    phoneMasked: json['phone_masked'] as String?,
    status: json['status'] as String? ?? 'active',
    facilities: [
      for (final item in (json['facilities'] as List? ?? const []))
        if (item case {'id': final String id, 'name': final String name})
          (id: id, name: name),
    ],
    access: GuardAccess.fromJson(
      (json['access'] as Map?)?.cast<String, dynamic>() ?? const {},
    ),
    onDutySince: DateTime.tryParse(json['on_duty_since'] as String? ?? ''),
    lastDutyEndedAt: DateTime.tryParse(
      json['last_duty_ended_at'] as String? ?? '',
    ),
  );

  final String id;
  final String guardId;
  final String name;
  final String? phoneMasked;

  /// active, paused or locked (too many wrong PINs).
  final String status;
  final List<({String id, String name})> facilities;
  final GuardAccess access;
  final DateTime? onDutySince;
  final DateTime? lastDutyEndedAt;

  bool get isPaused => status == 'paused';
  bool get isLocked => status == 'locked';
}

/// One duty shift, from signing in to signing out.
class GuardShift {
  const GuardShift({
    required this.startedAt,
    required this.endedAt,
    required this.endReason,
    required this.minutes,
  });

  factory GuardShift.fromJson(Map<String, dynamic> json) => GuardShift(
    startedAt: DateTime.parse(json['started_at'] as String),
    endedAt: DateTime.tryParse(json['ended_at'] as String? ?? ''),
    endReason: json['end_reason'] as String?,
    minutes: (json['minutes'] as num?)?.toInt() ?? 0,
  );

  final DateTime startedAt;
  final DateTime? endedAt;
  final String? endReason;
  final int minutes;
}

final guardsProvider = FutureProvider.autoDispose<List<GateGuardInfo>>((
  ref,
) async {
  final data = (await ref
      .watch(apiClientProvider)
      .get('/owner/guards'))['data'];
  if (data is! List) throw const ApiException(code: ApiErrorCode.unknown);
  return [
    for (final item in data)
      if (item is Map) GateGuardInfo.fromJson(item.cast<String, dynamic>()),
  ];
});

final guardDutyProvider = FutureProvider.autoDispose
    .family<List<GuardShift>, String>((ref, id) async {
      final data = (await ref
          .watch(apiClientProvider)
          .get('/owner/guards/$id/duty'))['data'];
      if (data is! List) throw const ApiException(code: ApiErrorCode.unknown);
      return [
        for (final item in data)
          if (item is Map) GuardShift.fromJson(item.cast<String, dynamic>()),
      ];
    });

String _time(BuildContext context, DateTime value) =>
    TimeOfDay.fromDateTime(value.toLocal()).format(context);

String _date(BuildContext context, DateTime value) {
  final local = value.toLocal();
  return MaterialLocalizations.of(context).formatMediumDate(local);
}

/// Shows a new Guard ID and PIN once, to hand to the guard.
Future<void> _showPin(
  BuildContext context, {
  required String name,
  required String guardId,
  required String pin,
}) {
  final l10n = context.l10n;
  final text = context.text;

  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => AlertDialog(
      title: Text(l10n.guardPinTitle(name)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.guardIdLabel, style: text.bodySmall),
          SelectableText(guardId, style: text.h2),
          const Gap.md(),
          Text(l10n.guardPinLabel, style: text.bodySmall),
          SelectableText(pin, style: text.display),
          const Gap.md(),
          Text(l10n.guardPinShownOnce, style: text.body),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () {
            Clipboard.setData(
              ClipboardData(text: l10n.guardPinShare(guardId, pin)),
            );
            Navigator.of(context).pop();
          },
          child: Text(l10n.guardPinCopy),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.guardPinDone),
        ),
      ],
    ),
  );
}

/// The owner's gate guards: who is on duty now, and adding one.
class GuardsScreen extends ConsumerWidget {
  const GuardsScreen({super.key});

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final added = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      // Over the tab bar, so the button at the bottom is never hidden.
      useRootNavigator: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _AddGuardSheet(),
    );
    if (added == null || !context.mounted) return;
    ref.invalidate(guardsProvider);
    await _showPin(
      context,
      name: added['name'] as String? ?? '',
      guardId: added['guard_id'] as String? ?? '',
      pin: added['pin'] as String? ?? '',
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final text = context.text;
    final colors = context.colors;
    final guards = ref.watch(guardsProvider);
    final hasGate =
        ref.watch(gateFacilitiesProvider).valueOrNull?.isNotEmpty ?? false;

    return AppScaffold(
      title: l10n.guardsTitle,
      bottom: PrimaryButton(
        label: l10n.guardsAdd,
        onPressed: () => _add(context, ref),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Gap.md(),
          // The owner at the gate: the same gate screens a guard sees.
          if (hasGate) ...[
            AppListGroup(
              children: [
                AppListRow(
                  icon: Icons.qr_code_scanner,
                  title: l10n.profileGateMode,
                  subtitle: l10n.profileGateModeHint,
                  onTap: () => ref
                      .read(ownerGateModeProvider.notifier)
                      .choose(gate: true),
                ),
              ],
            ),
            const Gap.xl(),
          ],
          Text(l10n.guardsSectionTitle, style: text.h3),
          const Gap.xs(),
          Text(
            l10n.guardsIntro,
            style: text.body.copyWith(color: colors.textSecondary),
          ),
          const Gap.lg(),
          switch (guards) {
            AsyncError(:final error) when !guards.hasValue => ErrorState(
              failure: error is ApiException
                  ? error
                  : const ApiException(code: ApiErrorCode.unknown),
              onRetry: () => ref.invalidate(guardsProvider),
            ),
            AsyncValue(:final value?) when value.isEmpty => EmptyState(
              icon: Icons.badge_outlined,
              title: l10n.guardsEmptyTitle,
              body: l10n.guardsEmptyBody,
            ),
            AsyncValue(:final value?) => AppListGroup(
              children: [
                for (final guard in value)
                  AppListRow(
                    icon: guard.onDutySince != null
                        ? Icons.verified_user
                        : Icons.badge_outlined,
                    tone: guard.onDutySince != null
                        ? colors.tone(StatusTone.success)
                        : null,
                    title: '${guard.name} · ${guard.guardId}',
                    subtitle: _statusLine(context, guard),
                    onTap: () => context.push(Routes.ownerGuard(guard.id)),
                  ),
              ],
            ),
            _ => const SkeletonCard(),
          },
          const Gap.xl(),
        ],
      ),
    );
  }
}

String _statusLine(BuildContext context, GateGuardInfo guard) {
  final l10n = context.l10n;
  if (guard.isPaused) return l10n.guardStatusPaused;
  if (guard.isLocked) return l10n.guardStatusLocked;
  final since = guard.onDutySince;
  if (since != null) return l10n.guardOnDutySince(_time(context, since));
  final last = guard.lastDutyEndedAt;
  if (last != null) {
    return l10n.guardOffDutySince(
      '${_date(context, last)}, ${_time(context, last)}',
    );
  }
  return l10n.guardNeverOnDuty;
}

/// The four switches, as list rows with a switch each.
class _AccessSwitches extends StatelessWidget {
  const _AccessSwitches({required this.access, required this.onChanged});

  final GuardAccess access;
  final ValueChanged<GuardAccess>? onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final onChanged = this.onChanged;

    Widget row(String title, String hint, bool value, GuardAccess changed) =>
        SwitchListTile.adaptive(
          contentPadding: EdgeInsets.zero,
          title: Text(title),
          subtitle: Text(hint),
          value: value,
          onChanged: onChanged == null ? null : (_) => onChanged(changed),
        );

    return Column(
      children: [
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          value: true,
          onChanged: null,
          title: Text(l10n.guardAccessCheckInOut),
          subtitle: Text(l10n.guardAccessAlways),
        ),
        row(
          l10n.guardAccessWalkIns,
          l10n.guardAccessWalkInsHint,
          access.parkWalkIns,
          access.copyWith(parkWalkIns: !access.parkWalkIns),
        ),
        row(
          l10n.guardAccessCollect,
          l10n.guardAccessCollectHint,
          access.collectPayment,
          access.copyWith(collectPayment: !access.collectPayment),
        ),
        row(
          l10n.guardAccessParked,
          l10n.guardAccessParkedHint,
          access.seeParked,
          access.copyWith(seeParked: !access.seeParked),
        ),
        row(
          l10n.guardAccessArriving,
          l10n.guardAccessArrivingHint,
          access.seeArriving,
          access.copyWith(seeArriving: !access.seeArriving),
        ),
      ],
    );
  }
}

/// The owner's approved facilities to choose from, ticked or not.
class _FacilityChoice extends ConsumerWidget {
  const _FacilityChoice({required this.chosen, required this.onChanged});

  final Set<String> chosen;
  final ValueChanged<Set<String>>? onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final facilities = ref.watch(gateFacilitiesProvider);
    final onChanged = this.onChanged;

    return switch (facilities) {
      AsyncValue(:final value?) when value.isEmpty => Text(
        l10n.guardNoFacilities,
        style: context.text.body.copyWith(color: context.colors.textSecondary),
      ),
      AsyncValue(:final value?) => Column(
        children: [
          for (final facility in value)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(facility.name),
              value: chosen.contains(facility.id),
              onChanged: onChanged == null
                  ? null
                  : (on) => onChanged(
                      on ?? false
                          ? {...chosen, facility.id}
                          : ({...chosen}..remove(facility.id)),
                    ),
            ),
        ],
      ),
      _ => const SkeletonCard(),
    };
  }
}

/// Adding a guard: name, mobile, facilities and access. Closes with the
/// API's answer, which carries the Guard ID and PIN.
class _AddGuardSheet extends ConsumerStatefulWidget {
  const _AddGuardSheet();

  @override
  ConsumerState<_AddGuardSheet> createState() => _AddGuardSheetState();
}

class _AddGuardSheetState extends ConsumerState<_AddGuardSheet> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  Set<String> _facilities = {};
  GuardAccess _access = GuardAccess.everything;
  bool _busy = false;
  String? _nameError;
  String? _phoneError;
  String? _error;

  @override
  void initState() {
    super.initState();
    // One facility: choose it already, as soon as the list is known.
    ref.listenManual(gateFacilitiesProvider, (_, next) {
      final facilities = next.valueOrNull;
      if (_facilities.isEmpty && facilities != null && facilities.length == 1) {
        setState(() => _facilities = {facilities.single.id});
      }
    }, fireImmediately: true);
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final l10n = context.l10n;
    final name = _name.text.trim();
    final phone = PhoneNumber.toE164(_phone.text);
    setState(() {
      _nameError = name.isEmpty ? l10n.guardNameMissing : null;
      _phoneError = phone == null ? l10n.phoneInvalid : null;
      _error = _facilities.isEmpty ? l10n.guardChooseFacility : null;
    });
    if (_nameError != null || _phoneError != null || _error != null) return;

    setState(() => _busy = true);
    try {
      final data = ApiClient.object(
        await ref
            .read(apiClientProvider)
            .post(
              '/owner/guards',
              body: {
                'name': name,
                'phone': phone,
                'facility_ids': _facilities.toList(),
                'access': _access.toJson(),
              },
            ),
      );
      if (mounted) Navigator.of(context).pop(data);
    } on ApiException catch (failure) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = failure.code == ApiErrorCode.attendantNotAllowed
            ? l10n.attendantsSelf
            : l10n.describe(failure);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final error = _error;

    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          AppSize.screenPadding,
          0,
          AppSize.screenPadding,
          AppSpace.xl + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.guardsAdd, style: context.text.h2),
            const Gap.md(),
            AppTextField(
              label: l10n.guardNameLabel,
              controller: _name,
              autofocus: true,
              enabled: !_busy,
              errorText: _nameError,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
            ),
            const Gap.sm(),
            AppTextField(
              label: l10n.guardPhoneLabel,
              helperText: l10n.guardPhoneHelp,
              controller: _phone,
              enabled: !_busy,
              errorText: _phoneError,
              keyboardType: TextInputType.phone,
              prefixText: '${PhoneNumber.countryCode} ',
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(PhoneNumber.nationalLength),
              ],
            ),
            SectionHeader(l10n.guardFacilitiesTitle),
            _FacilityChoice(
              chosen: _facilities,
              onChanged: _busy
                  ? null
                  : (chosen) => setState(() => _facilities = chosen),
            ),
            SectionHeader(l10n.guardAccessTitle),
            _AccessSwitches(
              access: _access,
              onChanged: _busy
                  ? null
                  : (access) => setState(() => _access = access),
            ),
            if (error != null) ...[
              const Gap.md(),
              AppBanner(tone: StatusTone.danger, message: error),
            ],
            const Gap.lg(),
            PrimaryButton(
              label: l10n.guardsAddAction,
              isLoading: _busy,
              onPressed: _submit,
            ),
          ],
        ),
      ),
    );
  }
}

/// One guard: their Guard ID and duty, facilities and access (saved as
/// they change), a new PIN, pause or resume, remove, and the duty log.
class GuardScreen extends ConsumerStatefulWidget {
  const GuardScreen({required this.id, super.key});

  final String id;

  @override
  ConsumerState<GuardScreen> createState() => _GuardScreenState();
}

class _GuardScreenState extends ConsumerState<GuardScreen> {
  bool _busy = false;
  String? _error;

  ApiClient get _api => ref.read(apiClientProvider);

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      ref
        ..invalidate(guardsProvider)
        ..invalidate(guardDutyProvider(widget.id));
    } on ApiException catch (failure) {
      if (mounted) setState(() => _error = context.l10n.describe(failure));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _update(Map<String, Object?> body) =>
      _run(() => _api.patch('/owner/guards/${widget.id}', body: body));

  Future<void> _resetPin(GateGuardInfo guard) async {
    final l10n = context.l10n;
    final confirmed = await showConfirmDialog(
      context,
      title: l10n.guardResetPinTitle,
      body: l10n.guardResetPinBody,
      confirmLabel: l10n.guardResetPin,
      cancelLabel: l10n.actionCancel,
    );
    if (!confirmed || !mounted) return;
    String? pin;
    await _run(() async {
      final data = ApiClient.object(
        await _api.post('/owner/guards/${widget.id}/reset-pin'),
      );
      pin = data['pin'] as String?;
    });
    final newPin = pin;
    if (newPin != null && mounted) {
      await _showPin(
        context,
        name: guard.name,
        guardId: guard.guardId,
        pin: newPin,
      );
    }
  }

  Future<void> _pause(GateGuardInfo guard) async {
    final l10n = context.l10n;
    if (!guard.isPaused) {
      final confirmed = await showConfirmDialog(
        context,
        title: l10n.guardPauseTitle,
        body: l10n.guardPauseBody,
        confirmLabel: l10n.guardPause,
        cancelLabel: l10n.actionCancel,
        isDestructive: true,
      );
      if (!confirmed || !mounted) return;
    }
    await _run(
      () => _api.post(
        '/owner/guards/${widget.id}/${guard.isPaused ? 'resume' : 'pause'}',
      ),
    );
  }

  Future<void> _remove() async {
    final l10n = context.l10n;
    final confirmed = await showConfirmDialog(
      context,
      title: l10n.guardRemoveTitle,
      body: l10n.guardRemoveBody,
      confirmLabel: l10n.guardRemove,
      cancelLabel: l10n.actionCancel,
      isDestructive: true,
    );
    if (!confirmed || !mounted) return;
    await _run(() => _api.delete('/owner/guards/${widget.id}'));
    if (mounted && _error == null) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = context.text;
    final colors = context.colors;
    final guards = ref.watch(guardsProvider);
    final guard = guards.valueOrNull
        ?.where((g) => g.id == widget.id)
        .firstOrNull;
    final error = _error;

    if (guard == null) {
      return AppScaffold(
        title: l10n.guardsTitle,
        body: guards.isLoading
            ? const SkeletonCard()
            : EmptyState(
                icon: Icons.badge_outlined,
                title: l10n.guardGoneTitle,
                body: l10n.guardGoneBody,
              ),
      );
    }

    final duty = ref.watch(guardDutyProvider(widget.id));
    final (StatusTone tone, String status) = guard.isPaused
        ? (StatusTone.warning, l10n.guardStatusPaused)
        : guard.isLocked
        ? (StatusTone.danger, l10n.guardStatusLocked)
        : guard.onDutySince != null
        ? (StatusTone.success, l10n.guardStatusOnDuty)
        : (StatusTone.neutral, l10n.guardStatusOffDuty);

    return AppScaffold(
      title: guard.name,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Gap.md(),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                StatusChip(tone: tone, label: status),
                const Gap.sm(),
                Text(l10n.guardIdLine(guard.guardId), style: text.h2),
                if (guard.phoneMasked case final phone?)
                  Text(
                    phone,
                    style: text.body.copyWith(color: colors.textSecondary),
                  ),
                Text(
                  _statusLine(context, guard),
                  style: text.body.copyWith(color: colors.textSecondary),
                ),
              ],
            ),
          ),
          if (error != null) ...[
            const Gap.md(),
            AppBanner(tone: StatusTone.danger, message: error),
          ],
          SectionHeader(l10n.guardFacilitiesTitle),
          _FacilityChoice(
            chosen: {for (final f in guard.facilities) f.id},
            onChanged: _busy
                ? null
                : (chosen) => chosen.isEmpty
                      ? setState(() => _error = l10n.guardChooseFacility)
                      : _update({'facility_ids': chosen.toList()}),
          ),
          SectionHeader(l10n.guardAccessTitle),
          _AccessSwitches(
            access: guard.access,
            onChanged: _busy
                ? null
                : (access) => _update({'access': access.toJson()}),
          ),
          const Gap.lg(),
          AppListGroup(
            children: [
              AppListRow(
                icon: Icons.pin_outlined,
                title: l10n.guardResetPin,
                subtitle: guard.isLocked
                    ? l10n.guardResetPinLockedHint
                    : l10n.guardResetPinHint,
                onTap: _busy ? null : () => _resetPin(guard),
              ),
              AppListRow(
                icon: guard.isPaused
                    ? Icons.play_circle_outline
                    : Icons.pause_circle_outline,
                title: guard.isPaused ? l10n.guardResume : l10n.guardPause,
                subtitle: guard.isPaused
                    ? l10n.guardResumeHint
                    : l10n.guardPauseHint,
                onTap: _busy ? null : () => _pause(guard),
              ),
              AppListRow(
                icon: Icons.person_remove_outlined,
                title: l10n.guardRemove,
                isDestructive: true,
                onTap: _busy ? null : _remove,
              ),
            ],
          ),
          SectionHeader(l10n.guardDutyLogTitle),
          switch (duty) {
            AsyncValue(:final value?) when value.isEmpty => Text(
              l10n.guardDutyLogEmpty,
              style: text.body.copyWith(color: colors.textSecondary),
            ),
            AsyncValue(:final value?) => AppListGroup(
              children: [
                for (final shift in value)
                  AppListRow(
                    icon: shift.endedAt == null
                        ? Icons.verified_user
                        : Icons.schedule,
                    tone: shift.endedAt == null
                        ? colors.tone(StatusTone.success)
                        : null,
                    title: _date(context, shift.startedAt),
                    subtitle: _shiftLine(context, shift),
                  ),
              ],
            ),
            AsyncError(:final error) => ErrorState(
              failure: error is ApiException
                  ? error
                  : const ApiException(code: ApiErrorCode.unknown),
              onRetry: () => ref.invalidate(guardDutyProvider(widget.id)),
            ),
            _ => const SkeletonCard(),
          },
          const Gap.xl(),
        ],
      ),
    );
  }

  String _shiftLine(BuildContext context, GuardShift shift) {
    final l10n = context.l10n;
    final start = _time(context, shift.startedAt);
    final end = shift.endedAt;
    final hours = l10n.guardDutyHours(shift.minutes ~/ 60, shift.minutes % 60);
    if (end == null) return l10n.guardDutyOpen(start, hours);
    final line = l10n.guardDutyClosed(start, _time(context, end), hours);
    return switch (shift.endReason) {
      'auto' => '$line · ${l10n.guardDutyEndedAuto}',
      'paused' || 'removed' => '$line · ${l10n.guardDutyEndedByOwner}',
      _ => line,
    };
  }
}
