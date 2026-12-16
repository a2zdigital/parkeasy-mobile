import 'package:app/core/theme/app_colors.dart';
import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/core/time/facility_time.dart';
import 'package:app/core/widgets/app_banner.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:app/core/widgets/status_chip.dart';
import 'package:app/features/owner/data/models/owner_check_review.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';

/// Under a bank account or UPI ID: who confirmed it, when the automatic
/// check will try again, and our team's review: "Ask staff to verify", the
/// request pending, or why they could not confirm it.
class CheckReviewPanel extends StatelessWidget {
  const CheckReviewPanel({
    required this.verifiedBy,
    required this.review,
    required this.nextRetryAt,
    required this.checkUnavailable,
    required this.canAsk,
    required this.isAsking,
    required this.onAsk,
    super.key,
  });

  final VerifiedBy? verifiedBy;
  final OwnerCheckReview? review;
  final DateTime? nextRetryAt;

  /// The automatic check could not be made; it is retried by itself.
  final bool checkUnavailable;

  /// The automatic check did not confirm it, so our team may be asked.
  final bool canAsk;
  final bool isAsking;
  final VoidCallback? onAsk;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).toLanguageTag();
    String at(DateTime time) =>
        FacilityTime.dayAndTime(time, FacilityTime.defaultZone, locale);
    final review = this.review;
    final retry = nextRetryAt;
    final byStaff = verifiedBy == VerifiedBy.staff;
    final pending = review?.status == ReviewStatus.pending;
    final rejected = review?.status == ReviewStatus.rejected;

    final children = <Widget>[
      if (byStaff)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: StatusChip(
            tone: StatusTone.success,
            icon: Icons.verified_user_outlined,
            label: l10n.checkVerifiedByTeam,
          ),
        ),
      if (!byStaff && pending)
        AppBanner(
          tone: StatusTone.info,
          icon: Icons.support_agent_outlined,
          message: switch (review?.requestedAt) {
            final asked? => l10n.checkReviewPendingSince(at(asked)),
            null => l10n.checkReviewPending,
          },
        ),
      if (!byStaff && rejected)
        AppBanner(
          tone: StatusTone.danger,
          message: switch (review?.reason) {
            final reason? when reason.trim().isNotEmpty =>
              l10n.checkReviewRejectedReason(reason),
            _ => l10n.checkReviewRejected,
          },
        ),
      if (!byStaff && !pending && checkUnavailable)
        AppBanner(
          tone: StatusTone.warning,
          icon: Icons.schedule_outlined,
          message: retry == null
              ? l10n.checkRetryAutomatically
              : l10n.checkRetryAt(at(retry)),
        ),
      if (!byStaff && !pending && canAsk)
        SecondaryButton(
          label: rejected ? l10n.checkAskStaffAgain : l10n.checkAskStaff,
          isLoading: isAsking,
          onPressed: isAsking ? null : onAsk,
        ),
    ];
    if (children.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (index, child) in children.indexed) ...[
            if (index > 0) const Gap.sm(),
            child,
          ],
        ],
      ),
    );
  }
}
