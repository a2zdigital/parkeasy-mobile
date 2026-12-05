import 'package:app/app/routes.dart';
import 'package:app/core/api/api_error_code.dart';
import 'package:app/core/api/api_exception.dart';
import 'package:app/core/files/picked_file.dart';
import 'package:app/core/providers.dart';
import 'package:app/core/theme/app_colors.dart';
import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/validation/identity_numbers.dart';
import 'package:app/core/widgets/api_error_text.dart';
import 'package:app/core/widgets/app_banner.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:app/core/widgets/app_card.dart';
import 'package:app/core/widgets/app_list_row.dart';
import 'package:app/core/widgets/app_scaffold.dart';
import 'package:app/core/widgets/app_text_field.dart';
import 'package:app/core/widgets/secure_area.dart';
import 'package:app/core/widgets/state_views.dart';
import 'package:app/features/auth/state/phone_number.dart';
import 'package:app/features/auth/state/registration_role.dart';
import 'package:app/features/auth/state/session_controller.dart';
import 'package:app/features/auth/state/session_state.dart';
import 'package:app/features/booking/ui/live_booking_refresh.dart';
import 'package:app/features/owner/data/models/owner_bank_account.dart';
import 'package:app/features/owner/data/models/owner_document.dart';
import 'package:app/features/owner/data/models/parking_owner.dart';
import 'package:app/features/owner/data/models/verification_status.dart';
import 'package:app/features/owner/state/bank_account_notifier.dart';
import 'package:app/features/owner/state/owner_application_notifier.dart';
import 'package:app/features/owner/state/owner_documents_notifier.dart';
import 'package:app/features/owner/ui/identity_cards_section.dart';
import 'package:app/features/owner/ui/owner_documents_section.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// The way into the owner area: apply, see where the application stands,
/// and enter once it is approved.
class OwnerApplicationScreen extends ConsumerStatefulWidget {
  const OwnerApplicationScreen({super.key});

  @override
  ConsumerState<OwnerApplicationScreen> createState() =>
      _OwnerApplicationScreenState();
}

class _OwnerApplicationScreenState
    extends ConsumerState<OwnerApplicationScreen> {
  final _name = TextEditingController();
  final _phone = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  void _submit({String? verifiedPhone}) => ref
      .read(ownerApplicationProvider.notifier)
      .apply(
        businessName: _name.text,
        contactPhone: verifiedPhone ?? _phone.text,
      );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final application = ref.watch(ownerApplicationProvider);
    final verifiedPhone = switch (ref.watch(sessionControllerProvider)) {
      SignedIn(user: final user, registrationRole: RegistrationRole.owner) =>
        user.phone,
      _ => null,
    };

    return application.when(
      loading: () => AppScaffold(
        title: l10n.profileOwnerArea,
        body: const Column(children: [Gap.lg(), SkeletonCard()]),
      ),
      error: (error, _) => AppScaffold(
        title: l10n.profileOwnerArea,
        body: Center(
          child: ErrorState(
            failure: error is ApiException
                ? error
                : const ApiException(code: ApiErrorCode.unknown),
            onRetry: () => ref.invalidate(ownerApplicationProvider),
          ),
        ),
      ),
      data: (state) {
        final existing = state.application;
        if (existing != null) return _Status(application: existing);

        final failure = state.failure;
        void clear(String _) =>
            ref.read(ownerApplicationProvider.notifier).clearProblems();

        return AppScaffold(
          title: l10n.ownerApplyTitle,
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Gap.md(),
              Text(
                l10n.ownerApplyBody,
                style: context.text.body.copyWith(
                  color: context.colors.textSecondary,
                ),
              ),
              const Gap.xl(),
              AppTextField(
                label: l10n.ownerBusinessName,
                controller: _name,
                enabled: !state.isSubmitting,
                errorText: state.isNameMissing
                    ? l10n.ownerBusinessNameRequired
                    : null,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                onChanged: clear,
              ),
              if (verifiedPhone != null) ...[
                const Gap.sm(),
                Text(
                  l10n.ownerVerifiedContact(PhoneNumber.format(verifiedPhone)),
                  style: context.text.body.copyWith(
                    color: context.colors.textSecondary,
                  ),
                ),
              ] else ...[
                const Gap.sm(),
                AppTextField(
                  label: l10n.ownerContactPhone,
                  controller: _phone,
                  enabled: !state.isSubmitting,
                  prefixText: '${PhoneNumber.countryCode} ',
                  helperText: l10n.phoneHelper,
                  errorText: state.isPhoneInvalid ? l10n.phoneInvalid : null,
                  keyboardType: TextInputType.phone,
                  textInputAction: TextInputAction.done,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(
                      PhoneNumber.nationalLength,
                    ),
                  ],
                  onChanged: clear,
                  onSubmitted: (_) => _submit(),
                ),
              ],
              if (failure != null) ...[
                const Gap.sm(),
                AppBanner(
                  tone: StatusTone.danger,
                  message: l10n.describe(failure),
                ),
              ],
            ],
          ),
          bottom: PrimaryButton(
            label: l10n.ownerApplySubmit,
            isLoading: state.isSubmitting,
            onPressed: () => _submit(verifiedPhone: verifiedPhone),
          ),
        );
      },
    );
  }
}

class _Status extends ConsumerWidget {
  const _Status({required this.application});

  final ParkingOwner application;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final colors = context.colors;
    final reason = application.rejectionReason;
    final isApproved =
        application.verificationStatus == VerificationStatus.approved;
    final isRejected =
        application.verificationStatus == VerificationStatus.rejected;
    if (!isApproved && !isRejected) {
      return _Checklist(application: application);
    }

    final (IconData icon, Color color, String title, String body) = isApproved
        ? (
            Icons.verified_outlined,
            colors.success.solid,
            l10n.ownerApprovedTitle,
            l10n.ownerApprovedBody(application.businessName),
          )
        : (
            Icons.block_outlined,
            colors.danger.solid,
            l10n.ownerRejectedTitle,
            l10n.ownerRejectedBody,
          );
    final hasOwnerRole = switch (ref.watch(sessionControllerProvider)) {
      SignedIn(user: final user) => user.isOwner,
      _ => false,
    };
    final applicationState = ref.watch(ownerApplicationProvider).valueOrNull;
    final isSubmitting = applicationState?.isSubmitting ?? false;
    final failure = applicationState?.failure;

    return AppScaffold(
      title: l10n.profileOwnerArea,
      scrollable: false,
      body: RefreshIndicator(
        onRefresh: () async => ref.invalidate(ownerApplicationProvider),
        child: ListView(
          children: [
            const Gap.xxl(),
            ExcludeSemantics(
              child: Icon(icon, size: AppSize.touchTarget, color: color),
            ),
            const Gap.lg(),
            Text(title, style: context.text.h2, textAlign: TextAlign.center),
            const Gap.sm(),
            Text(
              body,
              style: context.text.body.copyWith(color: colors.textSecondary),
              textAlign: TextAlign.center,
            ),
            // Rejected: what to fix, said plainly, before anything else.
            if (isRejected && reason != null && reason.isNotEmpty) ...[
              const Gap.lg(),
              AppBanner(
                tone: StatusTone.danger,
                message: l10n.ownerRejectedReason(reason),
              ),
            ],
            if (failure != null) ...[
              const Gap.sm(),
              AppBanner(
                tone: StatusTone.danger,
                message: l10n.describe(failure),
              ),
            ],
            const Gap.xl(),
            OwnerDocumentsSection(canRemove: !isApproved),
            const Gap.xl(),
          ],
        ),
      ),
      bottom: isApproved
          ? PrimaryButton(
              label: l10n.ownerAddFirstFacility,
              onPressed: hasOwnerRole
                  ? () => context.go(Routes.ownerFacilityNew)
                  : ref.read(ownerApplicationProvider.notifier).refresh,
            )
          : PrimaryButton(
              label: l10n.ownerApplyAgain,
              isLoading: isSubmitting,
              onPressed: isSubmitting
                  ? null
                  : () => ref.read(ownerApplicationProvider.notifier).reapply(),
            ),
    );
  }
}

/// Where a required step stands.
enum _StepState { todo, done, waiting, failed }

/// A pending application as a checklist: the PAN, then the bank account,
/// each with one action; Aadhaar and GST are optional and folded away. The
/// bottom button says what comes next, and while the application waits for
/// approval it is checked again every few seconds.
class _Checklist extends ConsumerStatefulWidget {
  const _Checklist({required this.application});

  final ParkingOwner application;

  @override
  ConsumerState<_Checklist> createState() => _ChecklistState();
}

class _ChecklistState extends ConsumerState<_Checklist> {
  final _panKey = GlobalKey();
  bool _showOptional = false;

  static _StepState panState(OwnerDocument? pan) => switch (pan) {
    null => _StepState.todo,
    OwnerDocument(identityStatus: 'verified') => _StepState.done,
    OwnerDocument(identityStatus: 'not_verified') => _StepState.failed,
    // Not answered yet, or the service could not be asked: the server
    // asks again by itself.
    _ => _StepState.waiting,
  };

  static _StepState bankState(OwnerBankAccount? account) =>
      switch (account?.status) {
        null => _StepState.todo,
        BankAccountStatus.verified => _StepState.done,
        BankAccountStatus.notFound => _StepState.failed,
        _ => _StepState.waiting,
      };

  Future<void> _refresh() async {
    await ref.read(ownerApplicationProvider.notifier).refresh();
    await ref.read(ownerDocumentsProvider.notifier).reload();
    ref.invalidate(bankAccountProvider);
  }

  void _toPan() {
    final target = _panKey.currentContext;
    if (target != null) {
      Scrollable.ensureVisible(target, duration: AppMotion.base);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final text = context.text;
    final documents =
        ref.watch(ownerDocumentsProvider).valueOrNull?.documents ??
        const <OwnerDocument>[];
    final bank = ref.watch(bankAccountProvider);
    final pan = IdentityCardsSection.cardOf(documents, IdentityCardKind.pan);
    final pan$ = panState(pan);
    final bank$ = bankState(bank.valueOrNull?.account);
    bool finished(_StepState s) =>
        s == _StepState.done || s == _StepState.waiting;
    final allDone = finished(pan$) && finished(bank$);
    final failure = ref.watch(ownerApplicationProvider).valueOrNull?.failure;

    Future<void> openBank() async {
      await context.push(Routes.ownerBankAccount);
      ref.invalidate(bankAccountProvider);
    }

    final PrimaryButton bottom;
    if (pan$ == _StepState.failed) {
      bottom = PrimaryButton(label: l10n.ownerFixPan, onPressed: _toPan);
    } else if (bank$ == _StepState.failed) {
      bottom = PrimaryButton(label: l10n.ownerFixBank, onPressed: openBank);
    } else if (allDone) {
      bottom = PrimaryButton(label: l10n.ownerWaitingApproval, onPressed: null);
    } else {
      bottom = PrimaryButton(label: l10n.ownerFinishSteps, onPressed: null);
    }

    return AppScaffold(
      title: l10n.profileOwnerArea,
      scrollable: false,
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          children: [
            // Checks again while something is with the server: approval,
            // or a PAN or bank check that it will repeat by itself.
            LiveBookingRefresh(
              active:
                  allDone ||
                  pan$ == _StepState.waiting ||
                  bank$ == _StepState.waiting,
              every: const Duration(seconds: 5),
              onTick: _refresh,
            ),
            const Gap.lg(),
            Text(l10n.ownerPendingTitle, style: text.h2),
            const Gap.xs(),
            Text(
              l10n.ownerPendingBody(widget.application.businessName),
              style: text.body.copyWith(color: colors.textSecondary),
            ),
            const Gap.md(),
            Text(l10n.ownerChecklistTitle, style: text.h3),
            const Gap.xs(),
            Text(
              l10n.ownerChecklistBody(widget.application.businessName),
              style: text.bodySmall.copyWith(color: colors.textSecondary),
            ),
            if (failure != null) ...[
              const Gap.sm(),
              AppBanner(
                tone: StatusTone.danger,
                message: l10n.describe(failure),
              ),
            ],
            const Gap.lg(),
            _StepCard(
              key: _panKey,
              number: 1,
              title: l10n.ownerStepPanTitle,
              state: pan$,
              child: _PanStep(pan: pan, state: pan$),
            ),
            const Gap.md(),
            _StepCard(
              number: 2,
              title: l10n.ownerStepBankTitle,
              state: bank$,
              child: _BankStep(bank: bank, state: bank$, onOpen: openBank),
            ),
            const Gap.lg(),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextAction(
                label: _showOptional
                    ? l10n.ownerOptionalHide
                    : l10n.ownerOptionalShow,
                onPressed: () => setState(() => _showOptional = !_showOptional),
              ),
            ),
            if (_showOptional) ...[
              const Gap.sm(),
              if (ref.watch(ownerDocumentsProvider).valueOrNull?.problem
                  case final problem?) ...[
                AppBanner(
                  tone: StatusTone.danger,
                  message: pickProblemText(l10n, problem),
                ),
                const Gap.sm(),
              ],
              const IdentityCardsSection(
                canRemove: true,
                kinds: [IdentityCardKind.aadhaar],
              ),
              const Gap.sm(),
              AppListGroup(
                children: [
                  AppListRow(
                    icon: Icons.receipt_long_outlined,
                    title: l10n.gstTitle,
                    subtitle: l10n.profileGstHint,
                    onTap: () => context.push(Routes.ownerGst),
                  ),
                ],
              ),
            ],
            if (!allDone && pan$ != _StepState.failed) ...[
              const Gap.lg(),
              Text(
                l10n.ownerFinishStepsHint,
                style: text.bodySmall.copyWith(color: colors.textSecondary),
              ),
            ],
            const Gap.xl(),
          ],
        ),
      ),
      bottom: bottom,
    );
  }
}

/// One required step: its number, title and where it stands.
class _StepCard extends StatelessWidget {
  const _StepCard({
    required this.number,
    required this.title,
    required this.state,
    required this.child,
    super.key,
  });

  final int number;
  final String title;
  final _StepState state;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final (IconData icon, Color color, String status) = switch (state) {
      _StepState.done => (
        Icons.check_circle,
        colors.success.solid,
        l10n.ownerStepDone,
      ),
      _StepState.waiting => (
        Icons.schedule,
        colors.warning.solid,
        l10n.ownerStepChecking,
      ),
      _StepState.failed => (
        Icons.error_outline,
        colors.danger.solid,
        l10n.ownerStepFailed,
      ),
      _StepState.todo => (
        Icons.radio_button_unchecked,
        colors.primary,
        l10n.ownerStepRequired,
      ),
    };

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            label: l10n.ownerStepLabel(number, title, status),
            excludeSemantics: true,
            child: Row(
              children: [
                Icon(icon, size: AppSize.iconSmall, color: color),
                const Gap.sm(),
                Expanded(
                  child: Text(
                    l10n.ownerStepHeading(number, title),
                    style: context.text.h3,
                  ),
                ),
                Text(
                  status,
                  style: context.text.bodySmall.copyWith(color: color),
                ),
              ],
            ),
          ),
          const Gap.md(),
          child,
        ],
      ),
    );
  }
}

/// The PAN: its number, checked by the identity service when sent. A photo
/// is optional. The result shows here; a refused number can be corrected.
class _PanStep extends ConsumerStatefulWidget {
  const _PanStep({required this.pan, required this.state});

  final OwnerDocument? pan;
  final _StepState state;

  @override
  ConsumerState<_PanStep> createState() => _PanStepState();
}

class _PanStepState extends ConsumerState<_PanStep> {
  final _number = TextEditingController();

  // Prefilled with the account's name; the owner corrects it to the PAN.
  final _name = TextEditingController();

  @override
  void initState() {
    super.initState();
    _name.text = switch (ref.read(sessionControllerProvider)) {
      SignedIn(:final user) => user.name ?? '',
      _ => '',
    };
  }

  PickedFile? _photo;
  DateTime? _dateOfBirth;
  bool _checked = false;

  @override
  void dispose() {
    _number.dispose();
    _name.dispose();
    super.dispose();
  }

  bool get _nameOk => _name.text.trim().length >= 2;

  bool get _numberOk =>
      IdentityNumbers.isValid(IdentityCardKind.pan, _number.text);

  Future<void> _pickPhoto() async {
    try {
      final file = await ref
          .read(filePickerServiceProvider)
          .pick(extensions: const ['pdf', 'jpg', 'jpeg', 'png']);
      if (file != null && mounted) setState(() => _photo = file);
    } on PickException catch (error) {
      ref.read(ownerDocumentsProvider.notifier).pickFailed(error.problem);
    }
  }

  Future<void> _pickDateOfBirth() async {
    final now = ref.read(clockProvider)();
    final picked = await showDatePicker(
      context: context,
      initialDate: _dateOfBirth ?? DateTime(now.year - 30),
      firstDate: DateTime(1900),
      lastDate: DateTime(now.year, now.month, now.day - 1),
    );
    if (picked != null && mounted) setState(() => _dateOfBirth = picked);
  }

  Future<void> _send({
    required bool needsDateOfBirth,
    required bool asksName,
  }) async {
    setState(() => _checked = true);
    if (!_numberOk) return;
    if (asksName && !_nameOk) return;
    if (needsDateOfBirth && _dateOfBirth == null) return;
    final sent = await ref
        .read(ownerDocumentsProvider.notifier)
        .upload(
          OwnerDocumentType.identity,
          _photo,
          documentNumber: IdentityNumbers.normalisePan(_number.text),
          identityKind: IdentityCardKind.pan.wire,
          dateOfBirth: needsDateOfBirth && _dateOfBirth != null
              ? isoDate(_dateOfBirth!)
              : null,
          nameOnPan: asksName ? _name.text.trim() : null,
        );
    if (sent && mounted) {
      _number.clear();
      setState(() {
        _photo = null;
        _checked = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = context.text;
    final colors = context.colors;
    final documents = ref.watch(ownerDocumentsProvider).valueOrNull;
    final busy = documents?.isBusy ?? true;
    // Failures are shown here only for a PAN sent from here, not for an
    // optional card sent from its own sheet.
    final failure = _checked ? documents?.failure : null;
    final problem = documents?.problem;
    final needsDateOfBirth = documents?.identity.panNeedsDateOfBirth ?? false;
    final asksName = documents?.identity.panAsksNameOnPan ?? false;
    String? apiError(String field) => failure?.fieldErrors[field]?.firstOrNull;
    final nameError = _checked && !_nameOk
        ? l10n.ownerPanNameMissing
        : apiError('name_on_pan');
    final dateError = _checked && _dateOfBirth == null
        ? l10n.identityPanDateOfBirthNeeded
        : apiError('date_of_birth');
    final pan = widget.pan;
    final fieldError = _checked && !_numberOk
        ? l10n.identityVerifyPan
        : failure?.fieldErrors['document_number']?.firstOrNull;
    final showForm = pan == null || widget.state == _StepState.failed;

    return SecureArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (pan != null) ...[
            Text(
              l10n.identityAddedNumber(pan.documentNumber ?? ''),
              style: text.body,
            ),
            const Gap.xs(),
            switch (widget.state) {
              _StepState.done => AppBanner(
                tone: StatusTone.success,
                message: l10n.ownerPanVerified,
              ),
              _StepState.failed => AppBanner(
                tone: StatusTone.danger,
                message: pan.identityMessage ?? l10n.ownerPanNotVerified,
              ),
              _ => AppBanner(
                tone: StatusTone.warning,
                message: l10n.ownerPanUnavailable,
              ),
            },
            if (showForm) const Gap.md(),
          ] else
            Text(
              l10n.ownerPanIntro,
              style: text.bodySmall.copyWith(color: colors.textSecondary),
            ),
          if (showForm) ...[
            const Gap.sm(),
            AppTextField(
              label: l10n.identityPanNumber,
              controller: _number,
              enabled: !busy,
              hintText: l10n.ownerPanHint,
              helperText: l10n.identityPanHelp,
              errorText: fieldError,
              textCapitalization: TextCapitalization.characters,
              inputFormatters: <TextInputFormatter>[
                IdentityNumbers.formatter(IdentityCardKind.pan),
              ],
              onChanged: (_) => setState(() {}),
            ),
            if (asksName) ...[
              const Gap.sm(),
              AppTextField(
                label: l10n.ownerPanNameLabel,
                controller: _name,
                enabled: !busy,
                helperText: l10n.ownerPanNameHelp,
                errorText: nameError,
                textCapitalization: TextCapitalization.characters,
                inputFormatters: [LengthLimitingTextInputFormatter(100)],
                onChanged: (_) => setState(() {}),
              ),
            ],
            if (needsDateOfBirth) ...[
              const Gap.sm(),
              Text(l10n.ownerPanDateOfBirthLabel, style: text.body),
              const Gap.xs(),
              SecondaryButton(
                label: _dateOfBirth == null
                    ? l10n.identityPanDateOfBirthChoose
                    : MaterialLocalizations.of(
                        context,
                      ).formatMediumDate(_dateOfBirth!),
                onPressed: busy ? null : _pickDateOfBirth,
              ),
              const Gap.xs(),
              Text(
                dateError ?? l10n.identityPanDateOfBirthHelp,
                style: text.bodySmall.copyWith(
                  color: dateError != null
                      ? colors.danger.solid
                      : colors.textSecondary,
                ),
              ),
            ],
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextAction(
                label: _photo == null
                    ? l10n.ownerPanAddPhoto
                    : l10n.identityFileChosen(_photo!.name),
                onPressed: busy ? null : _pickPhoto,
              ),
            ),
            if (problem != null) ...[
              AppBanner(
                tone: StatusTone.danger,
                message: pickProblemText(l10n, problem),
              ),
              const Gap.sm(),
            ],
            if (failure != null &&
                fieldError == null &&
                apiError('name_on_pan') == null &&
                apiError('date_of_birth') == null) ...[
              AppBanner(
                tone: StatusTone.danger,
                message: l10n.describe(failure),
              ),
              const Gap.sm(),
            ],
            PrimaryButton(
              label: l10n.ownerCheckPan,
              isLoading: busy && documents != null,
              onPressed: busy
                  ? null
                  : () => _send(
                      needsDateOfBirth: needsDateOfBirth,
                      asksName: asksName,
                    ),
            ),
          ],
        ],
      ),
    );
  }
}

/// The bank account: what the bank said, and the way to the bank screen.
class _BankStep extends StatelessWidget {
  const _BankStep({
    required this.bank,
    required this.state,
    required this.onOpen,
  });

  final AsyncValue<BankAccountState> bank;
  final _StepState state;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = context.text;
    final colors = context.colors;
    final account = bank.valueOrNull?.account;

    if (bank is AsyncLoading && account == null) {
      return const Skeleton(height: AppSize.controlHeight);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (account == null)
          Text(
            l10n.ownerBankIntro,
            style: text.bodySmall.copyWith(color: colors.textSecondary),
          )
        else ...[
          Text(
            l10n.bankAccountLine(account.accountNumberMasked, account.ifsc),
            style: text.body,
          ),
          const Gap.xs(),
          AppBanner(
            tone: switch (state) {
              _StepState.done => StatusTone.success,
              _StepState.failed => StatusTone.danger,
              _ => StatusTone.warning,
            },
            message: switch (state) {
              _StepState.done => l10n.bankVerifiedNoName,
              _StepState.failed => l10n.bankNotFoundBody,
              _ => l10n.bankUnavailableBody,
            },
          ),
        ],
        const Gap.sm(),
        if (state == _StepState.todo || state == _StepState.failed)
          SecondaryButton(
            label: account == null ? l10n.ownerAddBank : l10n.ownerFixBank,
            onPressed: onOpen,
          )
        else
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextAction(label: l10n.bankChangeAccount, onPressed: onOpen),
          ),
      ],
    );
  }
}
