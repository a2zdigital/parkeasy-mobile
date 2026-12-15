import 'package:app/app/routes.dart';
import 'package:app/core/api/api_error_code.dart';
import 'package:app/core/api/api_exception.dart';
import 'package:app/core/theme/app_colors.dart';
import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/validation/identity_numbers.dart';
import 'package:app/core/widgets/app_card.dart';
import 'package:app/core/widgets/app_list_row.dart';
import 'package:app/core/widgets/app_scaffold.dart';
import 'package:app/core/widgets/state_views.dart';
import 'package:app/core/widgets/status_chip.dart';
import 'package:app/features/auth/state/phone_number.dart';
import 'package:app/features/auth/state/session_controller.dart';
import 'package:app/features/auth/state/session_state.dart';
import 'package:app/features/owner/data/models/gst_registration.dart';
import 'package:app/features/owner/data/models/owner_document.dart';
import 'package:app/features/owner/data/models/parking_owner.dart';
import 'package:app/features/owner/data/models/verification_status.dart';
import 'package:app/features/owner/state/owner_application_notifier.dart';
import 'package:app/features/owner/state/owner_documents_notifier.dart';
import 'package:app/features/owner/ui/owner_gst_screen.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

ApiException _asFailure(Object error) => error is ApiException
    ? error
    : const ApiException(code: ApiErrorCode.unknown);

/// Profile > My details: everything the person has given the app, in one
/// read-only place. Personal details for everyone; for someone who applied
/// to list parking, also the business, the documents sent and the GST
/// registrations. Each part is changed on the screen that owns it.
class MyDetailsScreen extends ConsumerWidget {
  const MyDetailsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final session = ref.watch(sessionControllerProvider);
    if (session is! SignedIn) {
      // The router is about to leave this screen.
      return const SizedBox.shrink();
    }
    final user = session.user;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final application = ref.watch(ownerApplicationProvider);

    return AppScaffold(
      title: l10n.myDetailsTitle,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(l10n.myDetailsPersonal),
          _FactsCard(
            facts: [
              (l10n.myDetailsName, user.name ?? l10n.profileNameMissing),
              (l10n.profilePhone, PhoneNumber.format(user.phone)),
              (l10n.profileEmail, user.email ?? l10n.profileEmailMissing),
              (
                l10n.myDetailsMemberSince,
                DateFormat.yMMMd(locale).format(user.createdAt.toLocal()),
              ),
            ],
          ),
          ...application.when(
            data: (state) {
              final owner = state.application;
              if (owner == null) return const <Widget>[];
              return [
                SectionHeader(l10n.myDetailsBusiness),
                _BusinessCard(application: owner),
                SectionHeader(l10n.myDetailsDocuments),
                _DocumentsList(isOwner: user.isOwner),
                if (user.isOwner) ...[
                  SectionHeader(l10n.gstTitle),
                  const _GstList(),
                ],
              ];
            },
            loading: () => const [Gap.xl(), SkeletonCard()],
            error: (error, _) => [
              const Gap.xl(),
              ErrorState(
                failure: _asFailure(error),
                onRetry: () => ref.invalidate(ownerApplicationProvider),
              ),
            ],
          ),
          const Gap.xl(),
        ],
      ),
    );
  }
}

/// Label and value pairs in one card.
class _FactsCard extends StatelessWidget {
  const _FactsCard({required this.facts, this.footer});

  final List<(String label, String value)> facts;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final text = context.text;
    final footer = this.footer;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (index, (label, value)) in facts.indexed) ...[
            if (index > 0) const Gap.md(),
            MergeSemantics(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      label,
                      style: text.bodySmall.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  ),
                  const Gap.lg(),
                  Expanded(
                    flex: 2,
                    child: Text(
                      value,
                      style: text.body,
                      textAlign: TextAlign.end,
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (footer != null) ...[const Gap.md(), footer],
        ],
      ),
    );
  }
}

class _BusinessCard extends StatelessWidget {
  const _BusinessCard({required this.application});

  final ParkingOwner application;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final (tone, label) = switch (application.verificationStatus) {
      VerificationStatus.approved => (
        StatusTone.success,
        l10n.myDetailsApproved,
      ),
      VerificationStatus.rejected => (
        StatusTone.danger,
        l10n.myDetailsRejected,
      ),
      VerificationStatus.pending || VerificationStatus.unknown => (
        StatusTone.warning,
        l10n.myDetailsInReview,
      ),
    };
    final reason = application.rejectionReason;

    return _FactsCard(
      facts: [
        (l10n.myDetailsBusinessName, application.businessName),
        (
          l10n.myDetailsContactPhone,
          PhoneNumber.format(application.contactPhone),
        ),
        if (reason != null && reason.isNotEmpty) (l10n.myDetailsReason, reason),
      ],
      footer: Align(
        alignment: AlignmentDirectional.centerEnd,
        child: StatusChip(tone: tone, label: label),
      ),
    );
  }
}

class _DocumentsList extends ConsumerWidget {
  const _DocumentsList({required this.isOwner});

  final bool isOwner;

  static String _title(AppLocalizations l10n, OwnerDocument document) {
    if (document.type == OwnerDocumentType.identity) {
      for (final kind in IdentityCardKind.values) {
        if (IdentityNumbers.isStoredAs(kind, document.documentNumber)) {
          return switch (kind) {
            IdentityCardKind.aadhaar => l10n.identityAadhaar,
            IdentityCardKind.pan => l10n.identityPan,
          };
        }
      }
    }
    return switch (document.type) {
      OwnerDocumentType.identity => l10n.documentTypeIdentity,
      OwnerDocumentType.business => l10n.documentTypeBusiness,
      OwnerDocumentType.property => l10n.documentTypeProperty,
      OwnerDocumentType.licence => l10n.documentTypeLicence,
      OwnerDocumentType.unknown => document.fileName ?? document.type.wire,
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final documents = ref.watch(ownerDocumentsProvider);
    // Owners manage cards under Profile; applicants on their application.
    void manage() =>
        context.push(isOwner ? Routes.ownerProfileDocuments : Routes.owner);

    return documents.when(
      loading: () => const SkeletonCard(),
      error: (error, _) => ErrorState(
        failure: _asFailure(error),
        onRetry: () => ref.invalidate(ownerDocumentsProvider),
      ),
      data: (state) {
        if (state.documents.isEmpty) {
          return AppListGroup(
            children: [
              AppListRow(
                icon: Icons.upload_file_outlined,
                title: l10n.myDetailsNoDocuments,
                onTap: manage,
              ),
            ],
          );
        }
        return AppListGroup(
          children: [
            for (final document in state.documents)
              AppListRow(
                icon: document.type == OwnerDocumentType.identity
                    ? Icons.badge_outlined
                    : Icons.description_outlined,
                title: _title(l10n, document),
                subtitle: [
                  document.documentNumber ?? document.fileName,
                  if (document.expiresOn != null)
                    l10n.documentExpires(document.expiresOn!),
                ].join(' · '),
                trailing: switch (document.identityStatus) {
                  'verified' => StatusChip(
                    tone: StatusTone.success,
                    label: l10n.identityVerified,
                  ),
                  'not_verified' => StatusChip(
                    tone: StatusTone.warning,
                    label: l10n.myDetailsNotVerified,
                  ),
                  _ when document.isExpired => StatusChip(
                    tone: StatusTone.danger,
                    label: l10n.myDetailsExpired,
                  ),
                  _ => null,
                },
                onTap: manage,
              ),
          ],
        );
      },
    );
  }
}

class _GstList extends ConsumerWidget {
  const _GstList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final registrations = ref.watch(ownerGstRegistrationsProvider);
    void manage() => context.push(Routes.ownerProfileGst);

    return registrations.when(
      loading: () => const SkeletonCard(),
      error: (error, _) => ErrorState(
        failure: _asFailure(error),
        onRetry: () => ref.invalidate(ownerGstRegistrationsProvider),
      ),
      data: (items) => AppListGroup(
        children: [
          if (items.isEmpty)
            AppListRow(
              icon: Icons.receipt_long_outlined,
              title: l10n.myDetailsNoGst,
              onTap: manage,
            ),
          for (final item in items)
            AppListRow(
              icon: Icons.receipt_long_outlined,
              title: item.gstin,
              subtitle: item.legalName,
              trailing: switch (item.status) {
                GstRegistrationStatus.verified => StatusChip(
                  tone: StatusTone.success,
                  label: l10n.gstVerified,
                ),
                GstRegistrationStatus.rejected => StatusChip(
                  tone: StatusTone.danger,
                  label: l10n.gstRejected,
                ),
                _ => StatusChip(
                  tone: StatusTone.warning,
                  label: l10n.myDetailsInReview,
                ),
              },
              onTap: manage,
            ),
        ],
      ),
    );
  }
}
