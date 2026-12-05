import 'package:app/app/routes.dart';
import 'package:app/core/files/picked_file.dart';
import 'package:app/core/theme/app_colors.dart';
import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/validation/identity_numbers.dart';
import 'package:app/core/widgets/api_error_text.dart';
import 'package:app/core/widgets/app_banner.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:app/core/widgets/app_card.dart';
import 'package:app/core/widgets/app_text_field.dart';
import 'package:app/core/widgets/confirm_dialog.dart';
import 'package:app/core/widgets/secure_area.dart';
import 'package:app/features/auth/state/session_controller.dart';
import 'package:app/features/auth/state/session_state.dart';
import 'package:app/features/owner/data/models/owner_document.dart';
import 'package:app/features/owner/state/owner_documents_notifier.dart';
import 'package:app/features/owner/ui/aadhaar_digilocker_sheet.dart';
import 'package:app/features/owner/ui/owner_documents_section.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// The owner's identity cards: the PAN, which is required, and an Aadhaar,
/// which is optional. Each is added with its number, which is checked as it
/// is typed; a wrong number is not sent and the owner is asked to verify it.
/// The server checks it again, and its identity verification service
/// confirms whether it is genuine: a PAN at once (by its number alone; a
/// photo is optional), an Aadhaar when the owner shares it from DigiLocker.
class IdentityCardsSection extends ConsumerWidget {
  const IdentityCardsSection({
    required this.canRemove,
    this.onComplete,
    this.kinds = IdentityCardKind.values,
    super.key,
  });

  final bool canRemove;

  /// The cards shown; the guided application shows only the optional
  /// Aadhaar here, as the PAN is its own step.
  final List<IdentityCardKind> kinds;

  /// Called right after the owner saves a card once the PAN is in, so the
  /// screen can move on (to the home page).
  final VoidCallback? onComplete;

  static String cardLabel(AppLocalizations l10n, IdentityCardKind kind) =>
      switch (kind) {
        IdentityCardKind.aadhaar => l10n.identityAadhaar,
        IdentityCardKind.pan => l10n.identityPan,
      };

  /// The latest uploaded card of this kind, if any (a corrected card is
  /// sent again, so the newest one counts).
  static OwnerDocument? cardOf(
    List<OwnerDocument> documents,
    IdentityCardKind kind,
  ) {
    OwnerDocument? latest;
    for (final document in documents) {
      if (document.type == OwnerDocumentType.identity &&
          IdentityNumbers.isStoredAs(kind, document.documentNumber) &&
          (latest == null || !document.createdAt.isBefore(latest.createdAt))) {
        latest = document;
      }
    }
    return latest;
  }

  /// Whether the required card, the PAN, has been added.
  static bool requiredAdded(List<OwnerDocument> documents) =>
      cardOf(documents, IdentityCardKind.pan) != null;

  /// Whether the identity service confirmed the required card, the PAN.
  static bool requiredVerified(List<OwnerDocument> documents) =>
      cardOf(documents, IdentityCardKind.pan)?.identityStatus == 'verified';

  /// Whether the owner can still verify this Aadhaar card with DigiLocker:
  /// the identity service has not confirmed it, and staff are not already
  /// reviewing a mismatch.
  static bool canVerifyWithDigilocker(OwnerDocument card) =>
      card.identityStatus != 'verified' &&
      card.identityStatus != 'not_verified';

  Future<void> _remove(
    BuildContext context,
    WidgetRef ref,
    OwnerDocument document,
  ) async {
    final l10n = context.l10n;
    final confirmed = await showConfirmDialog(
      context,
      title: l10n.documentRemoveTitle,
      body: l10n.documentRemoveBody(
        document.fileName ?? document.documentNumber ?? '',
      ),
      confirmLabel: l10n.documentRemove,
      cancelLabel: l10n.actionCancel,
      isDestructive: true,
    );
    if (confirmed) {
      await ref.read(ownerDocumentsProvider.notifier).remove(document);
    }
  }

  /// Adds one card. After the Aadhaar card, the owner verifies it with
  /// DigiLocker (or chooses to later) and goes straight on to the PAN.
  Future<void> _addCard(
    BuildContext context,
    WidgetRef ref,
    IdentityCardKind kind,
  ) async {
    List<OwnerDocument> documents() =>
        ref.read(ownerDocumentsProvider).valueOrNull?.documents ??
        const <OwnerDocument>[];

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SecureArea(child: _IdentityCardSheet(kind: kind)),
    );
    if (saved != true || !context.mounted) return;

    if (kind == IdentityCardKind.aadhaar) {
      final aadhaar = cardOf(documents(), IdentityCardKind.aadhaar);
      if (aadhaar != null && canVerifyWithDigilocker(aadhaar)) {
        final next = await showAadhaarDigilockerSheet(context);
        if (next == null || !context.mounted) return;
      }
      if (kinds.contains(IdentityCardKind.pan) &&
          cardOf(documents(), IdentityCardKind.pan) == null) {
        await showModalBottomSheet<bool>(
          context: context,
          isScrollControlled: true,
          builder: (context) => const SecureArea(
            child: _IdentityCardSheet(kind: IdentityCardKind.pan),
          ),
        );
        if (!context.mounted) return;
      }
    }
    if (requiredAdded(documents())) onComplete?.call();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final text = context.text;
    final colors = context.colors;
    final documents =
        ref.watch(ownerDocumentsProvider).valueOrNull?.documents ??
        const <OwnerDocument>[];
    final busy = ref.watch(ownerDocumentsProvider).valueOrNull?.isBusy ?? true;

    // No screenshots while identity cards are on screen.
    return SecureArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (kinds.contains(IdentityCardKind.pan)) ...[
            Text(l10n.identityCardsTitle, style: text.h3),
            const Gap.xs(),
            Text(
              l10n.identityCardsHint,
              style: text.bodySmall.copyWith(color: colors.textSecondary),
            ),
            const Gap.md(),
          ],
          for (final (index, kind) in kinds.indexed) ...[
            if (index > 0) const Gap.sm(),
            Builder(
              builder: (context) {
                final card = cardOf(documents, kind);
                final note = card == null
                    ? null
                    : scanNote(l10n, card.scanStatus);
                return AppCard(
                  child: Row(
                    children: [
                      Icon(
                        card == null
                            ? Icons.badge_outlined
                            : Icons.verified_user_outlined,
                        color: card == null
                            ? colors.textSecondary
                            : colors.success.solid,
                      ),
                      const Gap.md(),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(cardLabel(l10n, kind), style: text.body),
                            if (kind == IdentityCardKind.aadhaar &&
                                card == null)
                              Text(
                                l10n.identityOptional,
                                style: text.bodySmall.copyWith(
                                  color: colors.textSecondary,
                                ),
                              ),
                            Text(
                              card == null
                                  ? l10n.identityNotAdded
                                  : card.fileName == null
                                  ? l10n.identityAddedNumberOnly(
                                      card.documentNumber ?? '',
                                    )
                                  : l10n.identityAddedNumber(
                                      card.documentNumber ?? '',
                                    ),
                              style: text.bodySmall.copyWith(
                                color: colors.textSecondary,
                              ),
                            ),
                            if (note != null)
                              Text(
                                note,
                                style: text.bodySmall.copyWith(
                                  color: colors.textSecondary,
                                ),
                              ),
                            if (card?.identityStatus == 'verified')
                              Text(
                                l10n.identityVerified,
                                style: text.bodySmall.copyWith(
                                  color: colors.success.solid,
                                ),
                              )
                            else if (card?.identityStatus == 'not_verified')
                              Text(
                                l10n.identityNeedsReview,
                                style: text.bodySmall.copyWith(
                                  color: colors.textSecondary,
                                ),
                              ),
                            if (card != null &&
                                kind == IdentityCardKind.aadhaar &&
                                canVerifyWithDigilocker(card))
                              Align(
                                alignment: AlignmentDirectional.centerStart,
                                child: TextAction(
                                  label: l10n.identityVerifyWithDigilocker,
                                  onPressed: busy
                                      ? null
                                      : () =>
                                            showAadhaarDigilockerSheet(context),
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (card == null)
                        // With large text the label wraps, and the card's
                        // name keeps its room.
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: MediaQuery.sizeOf(context).width * 0.4,
                          ),
                          child: TextButton(
                            onPressed: busy
                                ? null
                                : () => _addCard(context, ref, kind),
                            child: Text(
                              l10n.identityAddCard(cardLabel(l10n, kind)),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        )
                      else if (canRemove)
                        IconButton(
                          tooltip: l10n.documentRemove,
                          icon: const Icon(Icons.delete_outline),
                          onPressed: busy
                              ? null
                              : () => _remove(context, ref, card),
                        ),
                    ],
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}

/// Number and file for one card. "Save card" checks the number first and
/// asks the owner to verify it when it is wrong; nothing is sent until it is
/// right and, for an Aadhaar, a file is chosen. A PAN may be sent by its
/// number alone.
class _IdentityCardSheet extends ConsumerStatefulWidget {
  const _IdentityCardSheet({required this.kind});

  final IdentityCardKind kind;

  @override
  ConsumerState<_IdentityCardSheet> createState() => _IdentityCardSheetState();
}

class _IdentityCardSheetState extends ConsumerState<_IdentityCardSheet> {
  final _number = TextEditingController();
  final _name = TextEditingController();

  @override
  void initState() {
    super.initState();
    _name.text = switch (ref.read(sessionControllerProvider)) {
      SignedIn(:final user) => user.name ?? '',
      _ => '',
    };
  }

  bool get _asksName =>
      widget.kind == IdentityCardKind.pan &&
      (ref
              .read(ownerDocumentsProvider)
              .valueOrNull
              ?.identity
              .panAsksNameOnPan ??
          false);

  bool get _nameOk => _name.text.trim().length >= 2;
  PickedFile? _file;
  DateTime? _dateOfBirth;
  bool _checked = false;
  bool _fileMissing = false;
  bool _saving = false;

  bool get _needsDateOfBirth =>
      widget.kind == IdentityCardKind.pan &&
      (ref
              .read(ownerDocumentsProvider)
              .valueOrNull
              ?.identity
              .panNeedsDateOfBirth ??
          false);

  static String _ymd(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  Future<void> _pickDateOfBirth() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _dateOfBirth ?? DateTime(now.year - 30),
      firstDate: DateTime(1900),
      lastDate: DateTime(now.year, now.month, now.day - 1),
    );
    if (picked != null && mounted) setState(() => _dateOfBirth = picked);
  }

  @override
  void dispose() {
    _number.dispose();
    _name.dispose();
    super.dispose();
  }

  bool get _numberOk => IdentityNumbers.isValid(widget.kind, _number.text);

  Future<void> _pick() async {
    try {
      final file = await ref
          .read(filePickerServiceProvider)
          .pick(extensions: const ['pdf', 'jpg', 'jpeg', 'png']);
      if (file != null && mounted) {
        setState(() {
          _file = file;
          _fileMissing = false;
        });
      }
    } on PickException catch (error) {
      ref.read(ownerDocumentsProvider.notifier).pickFailed(error.problem);
      if (mounted) Navigator.of(context).pop();
    }
  }

  bool get _fileRequired => widget.kind == IdentityCardKind.aadhaar;

  Future<void> _save() async {
    setState(() {
      _checked = true;
      _fileMissing = _fileRequired && _file == null;
    });
    final file = _file;
    if (!_numberOk || _fileMissing) return;
    if (_asksName && !_nameOk) return;
    if (_needsDateOfBirth && _dateOfBirth == null) return;

    setState(() => _saving = true);
    final saved = await ref
        .read(ownerDocumentsProvider.notifier)
        .upload(
          OwnerDocumentType.identity,
          file,
          documentNumber: widget.kind == IdentityCardKind.pan
              ? IdentityNumbers.normalisePan(_number.text)
              : IdentityNumbers.aadhaarDigits(_number.text),
          identityKind: widget.kind.wire,
          dateOfBirth: _needsDateOfBirth && _dateOfBirth != null
              ? _ymd(_dateOfBirth!)
              : null,
          nameOnPan: _asksName ? _name.text.trim() : null,
        );
    if (!mounted) return;
    setState(() => _saving = false);
    if (saved) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = context.text;
    final colors = context.colors;
    final aadhaar = widget.kind == IdentityCardKind.aadhaar;
    final failure = ref.watch(ownerDocumentsProvider).valueOrNull?.failure;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpace.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.identityAddCard(
                  IdentityCardsSection.cardLabel(l10n, widget.kind),
                ),
                style: text.h3,
              ),
              const Gap.md(),
              AppTextField(
                label: aadhaar
                    ? l10n.identityAadhaarNumber
                    : l10n.identityPanNumber,
                controller: _number,
                autofocus: true,
                hintText: aadhaar ? '1234 5678 9012' : 'ABCDE1234F',
                helperText: aadhaar
                    ? l10n.identityAadhaarHelp
                    : l10n.identityPanHelp,
                errorText: _checked && !_numberOk
                    ? (aadhaar
                          ? l10n.identityVerifyAadhaar
                          : l10n.identityVerifyPan)
                    // The API's own words about the number, as it sent them.
                    : _checked
                    ? failure?.fieldErrors['document_number']?.firstOrNull
                    : null,
                keyboardType: aadhaar
                    ? TextInputType.number
                    : TextInputType.text,
                textCapitalization: aadhaar
                    ? TextCapitalization.none
                    : TextCapitalization.characters,
                inputFormatters: <TextInputFormatter>[
                  IdentityNumbers.formatter(widget.kind),
                ],
                onChanged: (_) => setState(() {}),
              ),
              if (aadhaar) ...[
                const Gap.xs(),
                Text(
                  l10n.identityAadhaarPrivacy,
                  style: text.bodySmall.copyWith(color: colors.textSecondary),
                ),
              ],
              if (_asksName) ...[
                const Gap.md(),
                AppTextField(
                  label: l10n.ownerPanNameLabel,
                  controller: _name,
                  helperText: l10n.ownerPanNameHelp,
                  errorText: _checked && !_nameOk
                      ? l10n.ownerPanNameMissing
                      : _checked
                      ? failure?.fieldErrors['name_on_pan']?.firstOrNull
                      : null,
                  textCapitalization: TextCapitalization.characters,
                  inputFormatters: [LengthLimitingTextInputFormatter(100)],
                  onChanged: (_) => setState(() {}),
                ),
              ],
              if (_needsDateOfBirth) ...[
                const Gap.md(),
                Text(l10n.identityPanDateOfBirth, style: text.body),
                const Gap.xs(),
                SecondaryButton(
                  label: _dateOfBirth == null
                      ? l10n.identityPanDateOfBirthChoose
                      : MaterialLocalizations.of(
                          context,
                        ).formatMediumDate(_dateOfBirth!),
                  onPressed: _saving ? null : _pickDateOfBirth,
                ),
                const Gap.xs(),
                Text(
                  _checked && _dateOfBirth == null
                      ? l10n.identityPanDateOfBirthNeeded
                      : l10n.identityPanDateOfBirthHelp,
                  style: text.bodySmall.copyWith(
                    color: _checked && _dateOfBirth == null
                        ? colors.danger.solid
                        : colors.textSecondary,
                  ),
                ),
              ],
              if (aadhaar) ...[
                const Gap.md(),
                AppBanner(
                  tone: StatusTone.info,
                  message: l10n.identityAadhaarMaskedHelp,
                ),
              ],
              const Gap.md(),
              SecondaryButton(
                label: _file == null
                    ? l10n.identityChooseFile
                    : l10n.identityFileChosen(_file!.name),
                onPressed: _saving ? null : _pick,
              ),
              if (!_fileRequired) ...[
                const Gap.xs(),
                Text(
                  l10n.identityPanPhotoOptional,
                  style: text.bodySmall.copyWith(color: colors.textSecondary),
                ),
              ],
              if (_fileMissing) ...[
                const Gap.xs(),
                Text(
                  l10n.identityFileNeeded,
                  style: text.bodySmall.copyWith(color: colors.danger.solid),
                ),
              ],
              if (failure != null &&
                  _checked &&
                  failure.fieldErrors['document_number'] == null) ...[
                const Gap.sm(),
                AppBanner(
                  tone: StatusTone.danger,
                  message: l10n.describe(failure),
                ),
              ],
              const Gap.lg(),
              PrimaryButton(
                label: l10n.identitySave,
                isLoading: _saving,
                onPressed: _saving ? null : _save,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// After both cards are saved: a short note, then the home page (the owner
/// area once the owner is approved, the app's home before that).
Future<void> goHomeAfterIdentityCards(
  BuildContext context,
  WidgetRef ref, {
  required bool ownerArea,
}) async {
  ScaffoldMessenger.maybeOf(
    context,
  )?.showSnackBar(SnackBar(content: Text(context.l10n.identityCardsSaved)));
  if (ownerArea) {
    context.go(Routes.ownerBookings);
    return;
  }
  await leaveApplicationForHome(context, ref);
}

/// An applicant waiting for review goes to the app's home. Their sign-up as
/// an owner is finished (the application is sent), so the app stops
/// bringing them back to the application page; it stays under Profile.
Future<void> leaveApplicationForHome(
  BuildContext context,
  WidgetRef ref,
) async {
  await ref.read(sessionControllerProvider.notifier).finishRegistration();
  if (context.mounted) context.go(Routes.explore);
}
