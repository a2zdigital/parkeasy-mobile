import 'package:app/core/api/api_error_code.dart';
import 'package:app/core/api/api_exception.dart';
import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/widgets/app_card.dart';
import 'package:app/core/widgets/app_scaffold.dart';
import 'package:app/core/widgets/copyable_detail.dart';
import 'package:app/core/widgets/state_views.dart';
import 'package:app/features/support/data/models/legal_document.dart';
import 'package:app/features/support/data/models/legal_kind.dart';
import 'package:app/features/support/state/app_info_providers.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

/// The privacy policy or the terms and conditions, as published on the
/// server: title, the day it applies from, and the text as plain
/// paragraphs. Open to everyone, signed in or not.
class LegalScreen extends ConsumerWidget {
  const LegalScreen({required this.kind, super.key});

  final LegalKind kind;

  static String title(AppLocalizations l10n, LegalKind kind) => switch (kind) {
    LegalKind.termsConditions => l10n.legalTermsConditions,
    LegalKind.privacyPolicy || LegalKind.unknown => l10n.legalPrivacyPolicy,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final document = ref.watch(legalDocumentProvider(kind));

    return AppScaffold(
      title: title(l10n, kind),
      body: document.when(
        loading: () => const Column(
          children: [Gap.lg(), SkeletonCard(), Gap.md(), SkeletonCard()],
        ),
        error: (error, _) => Padding(
          padding: const EdgeInsets.only(top: AppSpace.xxl),
          child: ErrorState(
            failure: error is ApiException
                ? error
                : const ApiException(code: ApiErrorCode.unknown),
            onRetry: () => ref.invalidate(legalDocumentProvider(kind)),
          ),
        ),
        data: (document) => document == null
            ? _NotPublished(kind: kind)
            : _Document(document: document),
      ),
    );
  }
}

class _Document extends StatelessWidget {
  const _Document({required this.document});

  final LegalDocument document;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = context.text;
    final colors = context.colors;
    final effective = document.effectiveDate;
    final locale = Localizations.localeOf(context).toLanguageTag();

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(header: true, child: Text(document.title, style: text.h2)),
          if (effective != null) ...[
            const Gap.xs(),
            Text(
              l10n.legalEffectiveFrom(
                DateFormat.yMMMMd(locale).format(effective),
              ),
              style: text.bodySmall.copyWith(color: colors.textSecondary),
            ),
          ],
          for (final paragraph in document.paragraphs) ...[
            const Gap.lg(),
            Text(paragraph, style: text.body),
          ],
        ],
      ),
    );
  }
}

/// Nothing is published yet. When the server has a web address for the
/// page, it is offered to copy.
class _NotPublished extends ConsumerWidget {
  const _NotPublished({required this.kind});

  final LegalKind kind;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final link = ref.watch(appInfoProvider).valueOrNull?.links.forKind(kind);

    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.xxl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          EmptyState(
            icon: Icons.article_outlined,
            title: l10n.legalNotPublishedTitle,
            body: l10n.legalNotPublishedBody,
          ),
          if (link != null) ...[
            const Gap.xl(),
            AppCard(
              child: CopyableDetail(
                icon: Icons.link,
                label: l10n.legalOnTheWeb,
                value: link,
                copyLabel: l10n.legalCopyLink,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
