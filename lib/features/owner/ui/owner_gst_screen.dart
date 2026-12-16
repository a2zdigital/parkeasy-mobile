import 'package:app/core/api/api_error_code.dart';
import 'package:app/core/api/api_exception.dart';
import 'package:app/core/theme/app_colors.dart';
import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/widgets/api_error_text.dart';
import 'package:app/core/widgets/app_banner.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:app/core/widgets/app_card.dart';
import 'package:app/core/widgets/app_scaffold.dart';
import 'package:app/core/widgets/app_text_field.dart';
import 'package:app/features/owner/data/models/gst_registration.dart';
import 'package:app/features/owner/data/owner_repository.dart';
import 'package:app/features/owner/state/gst_registration_notifier.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The owner's GST registrations, newest first.
final ownerGstRegistrationsProvider =
    FutureProvider.autoDispose<List<GstRegistration>>(
      (ref) => ref.watch(ownerRepositoryProvider).gstRegistrations(),
    );

/// GST registration, optional: one GSTIN field, checked by the API against
/// the GST records. Profile > GST and the application's optional section
/// show the same [GstStep].
class OwnerGstScreen extends StatelessWidget {
  const OwnerGstScreen({super.key});

  @override
  Widget build(BuildContext context) => AppScaffold(
    title: context.l10n.gstTitle,
    body: const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [Gap.md(), GstStep(), Gap.xl()],
    ),
  );
}

/// The registrations already sent, each with its result, and the GSTIN
/// form when there is none yet, the last one was rejected, or the owner
/// asks to add another state's.
class GstStep extends ConsumerStatefulWidget {
  const GstStep({super.key});

  @override
  ConsumerState<GstStep> createState() => _GstStepState();
}

class _GstStepState extends ConsumerState<GstStep> {
  final _gstin = TextEditingController();
  bool _busy = false;
  bool _adding = false;
  String? _error;
  String? _gstinError;

  /// The last failure was `PROVIDER_CHECK_IN_PROGRESS`: offer "Try again".
  bool _canRetry = false;

  @override
  void dispose() {
    _gstin.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final l10n = context.l10n;
    final gstin = _gstin.text.trim().toUpperCase();
    final problem = gstinProblem(gstin);
    setState(() {
      _error = null;
      _canRetry = false;
      _gstinError = problem == null
          ? null
          : gstinProblemText(l10n, problem, gstin.length);
    });
    if (_gstinError != null) return;
    setState(() => _busy = true);
    try {
      final added = await ref
          .read(addGstRegistrationProvider.notifier)
          .add(gstin);
      if (!mounted || added == null) return;
      _gstin.clear();
      setState(() {
        _busy = false;
        _adding = false;
      });
      ref.invalidate(ownerGstRegistrationsProvider);
    } on ApiException catch (failure) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _gstinError = failure.fieldErrors['gstin']?.firstOrNull;
        _error = _gstinError == null ? l10n.describe(failure) : null;
        _canRetry = failure.code == ApiErrorCode.providerCheckInProgress;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = context.text;
    final colors = context.colors;
    final registrations = ref.watch(ownerGstRegistrationsProvider);
    final items = registrations.valueOrNull ?? const <GstRegistration>[];
    final showForm =
        registrations.hasValue &&
        (items.isEmpty ||
            items.first.status == GstRegistrationStatus.rejected ||
            _adding);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.gstOptionalIntro,
          style: text.bodySmall.copyWith(color: colors.textSecondary),
        ),
        const Gap.md(),
        ...registrations.when(
          loading: () => const [SkeletonCard()],
          error: (error, _) => [
            AppBanner(
              tone: StatusTone.danger,
              message: error is ApiException
                  ? (error.code == ApiErrorCode.forbidden
                        ? l10n.gstApplyFirst
                        : l10n.describe(error))
                  : l10n.gstLoadFailed,
            ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextAction(
                label: l10n.actionTryAgain,
                onPressed: () => ref.invalidate(ownerGstRegistrationsProvider),
              ),
            ),
          ],
          data: (items) => [
            for (final item in items) ...[
              _RegistrationCard(item: item),
              const Gap.sm(),
            ],
          ],
        ),
        if (showForm) ...[
          AppTextField(
            label: l10n.gstGstin,
            controller: _gstin,
            errorText: _gstinError,
            hintText: l10n.gstGstinHint,
            textCapitalization: TextCapitalization.characters,
            // Letters and digits only, shown in capitals, never more than 15.
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp('[0-9A-Za-z]')),
              LengthLimitingTextInputFormatter(15),
              const _UpperCase(),
            ],
            enabled: !_busy,
            onSubmitted: (_) => _submit(),
          ),
          if (_error != null) ...[
            const Gap.sm(),
            AppBanner(tone: StatusTone.danger, message: _error!),
            if (_canRetry)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextAction(
                  label: l10n.actionTryAgain,
                  onPressed: _busy ? null : _submit,
                ),
              ),
          ],
          const Gap.sm(),
          SecondaryButton(
            label: l10n.gstCheck,
            onPressed: _busy ? null : _submit,
          ),
        ] else if (registrations.hasValue)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextAction(
              label: l10n.gstAddAnother,
              onPressed: () => setState(() => _adding = true),
            ),
          ),
      ],
    );
  }
}

class _RegistrationCard extends StatelessWidget {
  const _RegistrationCard({required this.item});

  final GstRegistration item;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final (tone, message) = switch (item.status) {
      GstRegistrationStatus.verified => (
        StatusTone.success,
        switch (item.serviceLegalName ?? item.legalName) {
          final name? => l10n.gstVerifiedAs(name),
          null => l10n.gstVerified,
        },
      ),
      GstRegistrationStatus.rejected => (
        StatusTone.danger,
        item.rejectionReason ?? l10n.gstRejected,
      ),
      _ => (StatusTone.warning, l10n.gstCheckingLater),
    };
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(item.gstin, style: context.text.h3),
          const Gap.xs(),
          Text(l10n.gstState(item.stateCode), style: context.text.bodySmall),
          const Gap.sm(),
          AppBanner(tone: tone, message: message),
        ],
      ),
    );
  }
}

/// The exact reason a GSTIN's format is wrong.
String gstinProblemText(
  AppLocalizations l10n,
  GstinProblem problem,
  int length,
) => switch (problem) {
  GstinProblem.characters => l10n.gstErrCharacters,
  GstinProblem.length => l10n.gstErrLength(length),
  GstinProblem.stateCode => l10n.gstErrState,
  GstinProblem.pan => l10n.gstErrPan,
  GstinProblem.panHolderType => l10n.gstErrHolderType,
  GstinProblem.entityNumber => l10n.gstErrEntity,
  GstinProblem.defaultCharacter => l10n.gstErrZ,
  GstinProblem.checksum => l10n.gstErrChecksum,
};

/// Shows what is typed in capitals.
class _UpperCase extends TextInputFormatter {
  const _UpperCase();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) => newValue.copyWith(text: newValue.text.toUpperCase());
}
