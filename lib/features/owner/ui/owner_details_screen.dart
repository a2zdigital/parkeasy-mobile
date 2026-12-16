import 'package:app/app/routes.dart';
import 'package:app/core/api/api_error_code.dart';
import 'package:app/core/api/api_exception.dart';
import 'package:app/core/providers.dart';
import 'package:app/core/theme/app_colors.dart';
import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/validation/identity_numbers.dart';
import 'package:app/core/widgets/api_error_text.dart';
import 'package:app/core/widgets/app_banner.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:app/core/widgets/app_card.dart';
import 'package:app/core/widgets/app_scaffold.dart';
import 'package:app/core/widgets/app_text_field.dart';
import 'package:app/core/widgets/secure_area.dart';
import 'package:app/core/widgets/state_views.dart';
import 'package:app/core/widgets/submit_error_banner.dart';
import 'package:app/features/owner/data/models/gst_registration.dart';
import 'package:app/features/owner/data/models/owner_onboarding.dart';
import 'package:app/features/owner/data/models/verification_status.dart';
import 'package:app/features/owner/state/owner_onboarding_notifier.dart';
import 'package:app/features/owner/state/upi_id_notifier.dart';
import 'package:app/features/owner/ui/aadhaar_digilocker_sheet.dart';
import 'package:app/features/owner/ui/owner_documents_section.dart';
import 'package:app/features/owner/ui/owner_gst_screen.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// The one owner-details screen: who the owner is, their PAN, where to pay
/// them, and optionally a UPI ID, a GSTIN and Aadhaar. One Submit sends it
/// all; each field's check shows on its field. Once the details are
/// accepted the owner moves on to adding a facility.
class OwnerDetailsScreen extends ConsumerWidget {
  const OwnerDetailsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final onboarding = ref.watch(ownerOnboardingProvider);

    // Accepted: wait for approval, which opens Add facility by itself.
    ref.listen(ownerOnboardingProvider, (previous, next) {
      final result = next.valueOrNull?.result;
      if (result != null &&
          result != previous?.valueOrNull?.result &&
          result.canContinue) {
        context.go(Routes.ownerWaiting, extra: result.fields);
      }
    });

    return SecureArea(
      child: onboarding.when(
        loading: () => AppScaffold(
          title: l10n.odTitle,
          body: const Column(
            children: [Gap.lg(), SkeletonCard(), Gap.md(), SkeletonCard()],
          ),
        ),
        error: (error, _) => AppScaffold(
          title: l10n.odTitle,
          body: Center(
            child: ErrorState(
              failure: error is ApiException
                  ? error
                  : const ApiException(code: ApiErrorCode.unknown),
              onRetry: () => ref.invalidate(ownerOnboardingProvider),
            ),
          ),
        ),
        data: (state) => _Form(state: state),
      ),
    );
  }
}

class _Form extends ConsumerStatefulWidget {
  const _Form({required this.state});

  final OwnerOnboardingState state;

  @override
  ConsumerState<_Form> createState() => _FormState();
}

/// The fields, by the API's names, so its refusals land on them.
abstract final class _F {
  static const fullName = 'full_name';
  static const businessName = 'business_name';
  static const pan = 'pan';
  static const nameOnPan = 'name_on_pan';
  static const dateOfBirth = 'date_of_birth';
  static const holder = 'bank_account.account_holder_name';
  static const number = 'bank_account.account_number';
  static const numberAgain = 'bank_account.account_number_confirmation';
  static const ifsc = 'bank_account.ifsc';
  static const upi = 'upi_id';
  static const gstin = 'gstin';

  static const all = [
    fullName,
    businessName,
    pan,
    nameOnPan,
    holder,
    number,
    numberAgain,
    ifsc,
    upi,
    gstin,
  ];
}

class _FormState extends ConsumerState<_Form> {
  late final Map<String, TextEditingController> _text;
  DateTime? _dateOfBirth;

  /// Local mistakes are shown only after the first Submit.
  bool _checked = false;

  /// Fields changed since the last result: their old result is hidden.
  final Set<OnboardingField> _edited = {};

  static final _ifscFormat = RegExp(r'^[A-Z]{4}0[A-Z0-9]{6}$');
  static final _numberFormat = RegExp(r'^[A-Z0-9]{6,20}$');

  @override
  void initState() {
    super.initState();
    final prefill = widget.state.prefill;
    _text = {for (final key in _F.all) key: TextEditingController()};
    _text[_F.fullName]!.text = prefill.fullName;
    _text[_F.businessName]!.text = prefill.businessName;
    _text[_F.holder]!.text = prefill.accountHolderName;
    _text[_F.ifsc]!.text = prefill.ifsc;
    _text[_F.gstin]!.text = prefill.gstin;
  }

  @override
  void dispose() {
    for (final controller in _text.values) {
      controller.dispose();
    }
    super.dispose();
  }

  String _value(String key) => _text[key]!.text.trim();

  static String _clean(String text) =>
      text.replaceAll(RegExp(r'[\s-]'), '').toUpperCase();

  /// What is wrong with the form before anything is sent.
  Map<String, String> _localErrors(AppLocalizations l10n) {
    final business = _value(_F.businessName);
    final nameOnPan = _value(_F.nameOnPan);
    final upi = _value(_F.upi);
    final gstin = _value(_F.gstin).toUpperCase();
    final holder = _value(_F.holder);
    final gstProblem = gstin.isEmpty ? null : gstinProblem(gstin);
    return {
      if (_value(_F.fullName).length < 2) _F.fullName: l10n.odFullNameMissing,
      if (business.isNotEmpty && business.length < 2)
        _F.businessName: l10n.odTooShort,
      if (!IdentityNumbers.isValidPan(_value(_F.pan)))
        _F.pan: l10n.identityVerifyPan,
      if (nameOnPan.isNotEmpty && nameOnPan.length < 2)
        _F.nameOnPan: l10n.odTooShort,
      if (holder.isNotEmpty && holder.length < 2) _F.holder: l10n.odTooShort,
      if (!_numberFormat.hasMatch(_clean(_value(_F.number))))
        _F.number: l10n.bankNumberInvalid,
      if (_clean(_value(_F.number)) != _clean(_value(_F.numberAgain)))
        _F.numberAgain: l10n.bankNumberMismatch,
      if (!_ifscFormat.hasMatch(_value(_F.ifsc).toUpperCase()))
        _F.ifsc: l10n.bankIfscInvalid,
      if (upi.isNotEmpty && !UpiIdNotifier.isValid(upi))
        _F.upi: l10n.upiIdInvalid,
      if (gstProblem != null)
        _F.gstin: gstinProblemText(l10n, gstProblem, gstin.length),
    };
  }

  Future<void> _submit() async {
    setState(() => _checked = true);
    if (_localErrors(context.l10n).isNotEmpty) return;
    String? optional(String key) => _value(key).isEmpty ? null : _value(key);
    setState(_edited.clear);
    await ref
        .read(ownerOnboardingProvider.notifier)
        .submit(
          OwnerOnboardingInput(
            fullName: _value(_F.fullName),
            businessName: optional(_F.businessName),
            pan: IdentityNumbers.normalisePan(_value(_F.pan)),
            dateOfBirth: _dateOfBirth == null ? null : isoDate(_dateOfBirth!),
            nameOnPan: optional(_F.nameOnPan),
            accountHolderName: optional(_F.holder),
            accountNumber: _clean(_value(_F.number)),
            accountNumberConfirmation: _clean(_value(_F.numberAgain)),
            ifsc: _value(_F.ifsc).toUpperCase(),
            upiId: optional(_F.upi),
            gstin: optional(_F.gstin)?.toUpperCase(),
          ),
        );
  }

  void _changed(String key, [OnboardingField? field]) {
    ref.read(ownerOnboardingProvider.notifier).clearFieldError(key);
    setState(() {
      if (field != null) _edited.add(field);
    });
  }

  Future<void> _pickDateOfBirth() async {
    final now = ref.read(clockProvider)();
    final picked = await showDatePicker(
      context: context,
      initialDate: _dateOfBirth ?? DateTime(now.year - 30),
      firstDate: DateTime(1901),
      lastDate: DateTime(now.year, now.month, now.day - 1),
    );
    if (picked != null && mounted) {
      setState(() {
        _dateOfBirth = picked;
        _edited.add(OnboardingField.pan);
      });
      ref
          .read(ownerOnboardingProvider.notifier)
          .clearFieldError(_F.dateOfBirth);
    }
  }

  /// The result of [field]'s check, unless the owner changed it since.
  OnboardingFieldResult? _result(OnboardingField field) =>
      _edited.contains(field) ? null : widget.state.result?.resultFor(field);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = context.text;
    final colors = context.colors;
    final state = widget.state;
    final prefill = state.prefill;
    final application = prefill.application;
    final busy = state.isSubmitting;
    final local = _checked ? _localErrors(l10n) : const <String, String>{};
    final failure = state.failure;
    final needsAttention =
        state.result?.status == OnboardingStatus.needsAttention;
    // Aadhaar is checked against an application, so it comes once one exists.
    final hasApplication = application != null || state.result != null;

    String? error(String key, [OnboardingField? field]) {
      final mine = local[key] ?? state.fieldErrors[key];
      if (mine != null) return mine;
      final result = field == null ? null : _result(field);
      if (result?.status == FieldCheckStatus.failed) {
        return result!.message.isEmpty ? l10n.odFieldFailed : result.message;
      }
      return null;
    }

    Widget field(
      String key,
      String label, {
      OnboardingField? checks,
      String? hint,
      String? helper,
      TextInputType? keyboard,
      TextCapitalization capitalization = TextCapitalization.none,
      List<TextInputFormatter>? formatters,
      TextInputAction action = TextInputAction.next,
    }) {
      final verified =
          checks != null &&
          _result(checks)?.status == FieldCheckStatus.verified;
      return Padding(
        padding: const EdgeInsets.only(bottom: AppSpace.sm),
        child: AppTextField(
          label: label,
          controller: _text[key],
          enabled: !busy,
          hintText: hint,
          helperText: helper,
          errorText: error(key, checks),
          keyboardType: keyboard,
          textCapitalization: capitalization,
          textInputAction: action,
          inputFormatters: formatters,
          suffixIcon: verified
              ? Icon(
                  Icons.check_circle,
                  color: colors.success.solid,
                  semanticLabel: l10n.odVerified,
                )
              : null,
          onChanged: (_) => _changed(key, checks),
        ),
      );
    }

    String? onFile(String? masked) =>
        masked == null ? null : l10n.odOnFile(masked);

    final dateError = state.fieldErrors[_F.dateOfBirth];

    return AppScaffold(
      title: l10n.odTitle,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Gap.md(),
          Text(
            l10n.odIntro,
            style: text.body.copyWith(color: colors.textSecondary),
          ),
          if (application?.verificationStatus ==
              VerificationStatus.rejected) ...[
            const Gap.md(),
            AppBanner(
              tone: StatusTone.danger,
              message: switch (application!.rejectionReason) {
                final reason? when reason.isNotEmpty =>
                  l10n.ownerRejectedReason(reason),
                _ => l10n.odRejected,
              },
            ),
          ] else if (application != null && state.result == null) ...[
            const Gap.md(),
            AppBanner(tone: StatusTone.info, message: l10n.odPendingNote),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextAction(
                label: l10n.odSeeStatus,
                onPressed: () => context.go(Routes.ownerWaiting),
              ),
            ),
          ],
          if (needsAttention) ...[
            const Gap.md(),
            AppBanner(tone: StatusTone.danger, message: l10n.odNeedsAttention),
          ],
          SectionHeader(l10n.odAboutYou),
          field(
            _F.fullName,
            l10n.odFullName,
            capitalization: TextCapitalization.words,
            formatters: [LengthLimitingTextInputFormatter(120)],
          ),
          field(
            _F.businessName,
            l10n.odBusinessName,
            helper: l10n.odBusinessHelp,
            capitalization: TextCapitalization.words,
            formatters: [LengthLimitingTextInputFormatter(150)],
          ),
          SectionHeader(l10n.odPanSection),
          field(
            _F.pan,
            l10n.identityPanNumber,
            checks: OnboardingField.pan,
            hint: l10n.ownerPanHint,
            helper: onFile(prefill.panOnFile) ?? l10n.identityPanHelp,
            capitalization: TextCapitalization.characters,
            formatters: [IdentityNumbers.formatter(IdentityCardKind.pan)],
          ),
          _FieldResult(result: _result(OnboardingField.pan)),
          Text(
            l10n.odPanExtrasHelp,
            style: text.bodySmall.copyWith(color: colors.textSecondary),
          ),
          const Gap.sm(),
          field(
            _F.nameOnPan,
            l10n.odNameOnPan,
            capitalization: TextCapitalization.characters,
            formatters: [LengthLimitingTextInputFormatter(100)],
          ),
          Text(l10n.odDateOfBirth, style: text.body),
          const Gap.xs(),
          Row(
            children: [
              Expanded(
                child: SecondaryButton(
                  label: _dateOfBirth == null
                      ? l10n.identityPanDateOfBirthChoose
                      : MaterialLocalizations.of(
                          context,
                        ).formatMediumDate(_dateOfBirth!),
                  onPressed: busy ? null : _pickDateOfBirth,
                ),
              ),
              if (_dateOfBirth != null) ...[
                const Gap.sm(),
                TextAction(
                  label: l10n.odClear,
                  onPressed: busy
                      ? null
                      : () => setState(() => _dateOfBirth = null),
                ),
              ],
            ],
          ),
          if (dateError != null) ...[
            const Gap.xs(),
            Text(
              dateError,
              style: text.bodySmall.copyWith(color: colors.danger.solid),
            ),
          ],
          SectionHeader(l10n.odBankSection),
          field(
            _F.holder,
            l10n.odHolderName,
            helper: l10n.odHolderHelp,
            capitalization: TextCapitalization.words,
            formatters: [LengthLimitingTextInputFormatter(100)],
          ),
          field(
            _F.number,
            l10n.bankNumberLabel,
            checks: OnboardingField.bankAccount,
            helper: onFile(prefill.accountOnFile),
            keyboard: TextInputType.visiblePassword,
            capitalization: TextCapitalization.characters,
            formatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9 \-]')),
              LengthLimitingTextInputFormatter(40),
            ],
          ),
          field(
            _F.numberAgain,
            l10n.bankNumberAgainLabel,
            keyboard: TextInputType.visiblePassword,
            capitalization: TextCapitalization.characters,
            formatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9 \-]')),
              LengthLimitingTextInputFormatter(40),
            ],
          ),
          field(
            _F.ifsc,
            l10n.bankIfscLabel,
            hint: l10n.bankIfscHint,
            helper: l10n.bankIfscHelp,
            capitalization: TextCapitalization.characters,
            formatters: [
              FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9]')),
              LengthLimitingTextInputFormatter(11),
            ],
          ),
          _FieldResult(result: _result(OnboardingField.bankAccount)),
          SectionHeader(l10n.odUpiSection),
          field(
            _F.upi,
            l10n.upiIdLabel,
            checks: OnboardingField.upiId,
            hint: l10n.upiIdHint,
            helper: onFile(prefill.upiOnFile) ?? l10n.upiIdHelp,
            keyboard: TextInputType.emailAddress,
            formatters: [
              FilteringTextInputFormatter.deny(RegExp(r'\s')),
              LengthLimitingTextInputFormatter(321),
            ],
          ),
          _FieldResult(result: _result(OnboardingField.upiId)),
          SectionHeader(l10n.odGstSection),
          field(
            _F.gstin,
            l10n.odGstLabel,
            checks: OnboardingField.gstin,
            helper: l10n.odGstHelp,
            capitalization: TextCapitalization.characters,
            action: TextInputAction.done,
            formatters: [
              FilteringTextInputFormatter.allow(RegExp('[0-9A-Za-z]')),
              LengthLimitingTextInputFormatter(15),
            ],
          ),
          _FieldResult(result: _result(OnboardingField.gstin)),
          SectionHeader(l10n.odAadhaarSection),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  hasApplication ? l10n.odAadhaarBody : l10n.odAadhaarLater,
                  style: text.bodySmall.copyWith(color: colors.textSecondary),
                ),
                if (hasApplication) ...[
                  const Gap.md(),
                  SecondaryButton(
                    label: l10n.odAadhaarButton,
                    onPressed: busy
                        ? null
                        : () => showAadhaarDigilockerSheet(context),
                  ),
                ],
              ],
            ),
          ),
          if (failure != null) ...[
            const Gap.md(),
            SubmitErrorBanner(message: l10n.describe(failure)),
          ],
          const Gap.xl(),
        ],
      ),
      bottom: PrimaryButton(
        label: l10n.odSubmit,
        isLoading: busy,
        onPressed: busy ? null : _submit,
      ),
    );
  }
}

/// A check that passed, or one still running, said under its field. A
/// failed check is the field's error instead.
class _FieldResult extends StatelessWidget {
  const _FieldResult({required this.result});

  final OnboardingFieldResult? result;

  @override
  Widget build(BuildContext context) {
    final result = this.result;
    if (result == null) return const SizedBox.shrink();
    final l10n = context.l10n;
    final colors = context.colors;
    final (IconData icon, Color color, String label) = switch (result.status) {
      FieldCheckStatus.verified => (
        Icons.check_circle,
        colors.success.solid,
        l10n.odVerified,
      ),
      FieldCheckStatus.pending => (
        Icons.schedule,
        colors.warning.solid,
        l10n.odChecking,
      ),
      _ => (Icons.info_outline, colors.textSecondary, ''),
    };
    if (result.status != FieldCheckStatus.verified &&
        result.status != FieldCheckStatus.pending) {
      return const SizedBox.shrink();
    }
    final line = result.message.isEmpty ? label : '$label · ${result.message}';

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.md),
      child: MergeSemantics(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: AppSize.iconSmall, color: color),
            const Gap.sm(),
            Expanded(
              child: Text(
                line,
                style: context.text.bodySmall.copyWith(
                  color: colors.textPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
