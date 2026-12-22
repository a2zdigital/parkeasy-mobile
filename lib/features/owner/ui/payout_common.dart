import 'package:app/core/theme/app_colors.dart';
import 'package:app/core/time/facility_time.dart';
import 'package:app/features/owner/data/models/owner_payout.dart';
import 'package:app/l10n/l10n.dart';

/// The words for a payout's status.
String payoutStatusLabel(AppLocalizations l10n, PayoutStatus status) =>
    switch (status) {
      PayoutStatus.pendingReview => l10n.payoutPendingReview,
      PayoutStatus.approved => l10n.payoutApproved,
      PayoutStatus.processing => l10n.payoutProcessing,
      PayoutStatus.paid => l10n.payoutPaid,
      PayoutStatus.failed => l10n.payoutFailed,
      PayoutStatus.rejected => l10n.payoutRejected,
      PayoutStatus.cancelled => l10n.payoutCancelled,
      PayoutStatus.notReceived => l10n.payoutNotReceived,
      PayoutStatus.unknown => status.wire,
    };

StatusTone payoutStatusTone(PayoutStatus status) => switch (status) {
  PayoutStatus.paid => StatusTone.success,
  PayoutStatus.pendingReview ||
  PayoutStatus.approved ||
  PayoutStatus.processing ||
  PayoutStatus.notReceived => StatusTone.warning,
  PayoutStatus.failed || PayoutStatus.rejected => StatusTone.danger,
  PayoutStatus.cancelled || PayoutStatus.unknown => StatusTone.neutral,
};

/// A payout time in words. Payouts have no facility, so the default zone
/// is used.
String payoutTime(DateTime instant, String locale) =>
    FacilityTime.dayAndTime(instant, FacilityTime.defaultZone, locale);
