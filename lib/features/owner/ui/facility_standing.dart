import 'package:app/core/theme/app_colors.dart';
import 'package:app/features/owner/data/models/approval_status.dart';
import 'package:app/features/owner/data/models/approval_tier.dart';
import 'package:app/features/owner/data/models/owner_parking_lot.dart';
import 'package:app/l10n/l10n.dart';
import 'package:intl/intl.dart';

/// Where a facility stands, in the words its owner sees. The API decides
/// every state; this only reads them.
extension FacilityStanding on OwnerParkingLot {
  /// Paused by staff, for a review; not the owner's own pause.
  bool get isHeld => pausedAt != null;

  /// Live with its earnings held for a while after each booking.
  bool isOnProbation(DateTime now) =>
      approvalStatus == ApprovalStatus.approved &&
      (probationUntil?.isAfter(now) ?? false);
}

String _date(DateTime instant, String locale) =>
    DateFormat.yMMMd(locale).format(instant.toLocal());

/// The short status for the list of facilities.
(String, StatusTone) facilityStatusChip(
  AppLocalizations l10n,
  OwnerParkingLot facility,
) {
  if (facility.isHeld) return (l10n.facilityHeldChip, StatusTone.warning);
  return switch (facility.approvalStatus) {
    ApprovalStatus.approved when !facility.isActive => (
      l10n.facilityInactive,
      StatusTone.neutral,
    ),
    ApprovalStatus.approved => (l10n.facilityApproved, StatusTone.success),
    ApprovalStatus.pending => (l10n.facilityPending, StatusTone.warning),
    ApprovalStatus.rejected => (l10n.facilityRejected, StatusTone.danger),
    ApprovalStatus.draft ||
    ApprovalStatus.unknown => (l10n.facilityDraft, StatusTone.neutral),
  };
}

/// A line under the facility in the list, when there is something to say.
String? facilityStatusLine(
  AppLocalizations l10n,
  OwnerParkingLot facility, {
  required DateTime now,
  required String locale,
}) {
  final reason = facility.pauseReason;
  if (facility.isHeld) {
    return reason == null || reason.isEmpty ? null : reason;
  }
  final until = facility.probationUntil;
  if (until != null && facility.isOnProbation(now)) {
    return l10n.facilityProbationShort(_date(until, locale));
  }
  final rejection = facility.rejectionReason;
  if (facility.approvalStatus == ApprovalStatus.rejected &&
      rejection != null &&
      rejection.isNotEmpty) {
    return rejection;
  }
  return null;
}

/// The banner at the top of a facility's page.
(StatusTone, String) facilityStatusNote(
  AppLocalizations l10n,
  OwnerParkingLot facility, {
  required DateTime now,
  required String locale,
}) {
  if (facility.isHeld) {
    final reason = facility.pauseReason;
    return (
      StatusTone.warning,
      reason == null || reason.isEmpty
          ? l10n.facilityHeldNoReason
          : l10n.facilityHeldNote(reason),
    );
  }
  final reason = facility.rejectionReason;
  final until = facility.probationUntil;
  return switch (facility.approvalStatus) {
    ApprovalStatus.approved when facility.isPaused => (
      StatusTone.warning,
      l10n.facilityPausedNote,
    ),
    ApprovalStatus.approved when until != null && facility.isOnProbation(now) =>
      (StatusTone.success, l10n.facilityProbationNote(_date(until, locale))),
    ApprovalStatus.approved => (StatusTone.success, l10n.facilityLiveNote),
    ApprovalStatus.pending when facility.approvalTier == ApprovalTier.high => (
      StatusTone.warning,
      l10n.facilityPendingStaffNote,
    ),
    ApprovalStatus.pending => (StatusTone.warning, l10n.facilityPendingNote),
    ApprovalStatus.rejected => (
      StatusTone.danger,
      reason == null || reason.isEmpty
          ? l10n.facilityRejectedNoReason
          : l10n.facilityRejectedNote(reason),
    ),
    ApprovalStatus.draft ||
    ApprovalStatus.unknown => (StatusTone.info, l10n.facilityDraftNote),
  };
}
