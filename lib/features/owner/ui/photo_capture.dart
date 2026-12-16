import 'package:app/core/api/api_error_code.dart';
import 'package:app/core/api/api_exception.dart';
import 'package:app/core/files/located_photo.dart';
import 'package:app/core/theme/app_colors.dart';
import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/core/widgets/app_banner.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Takes a facility, gate or amenity photo with the camera, stamped with
/// where and when. Null when the person backs out; a problem is handed to
/// [onProblem] for the screen to explain.
Future<LocatedPhoto?> takeFacilityPhoto(
  WidgetRef ref, {
  required ValueChanged<CaptureProblem> onProblem,
}) async {
  try {
    return await ref.read(photoCaptureProvider).capture();
  } on CaptureException catch (error) {
    onProblem(error.problem);
    return null;
  }
}

/// The words for a photo that could not be taken.
String captureProblemText(AppLocalizations l10n, CaptureProblem problem) =>
    switch (problem) {
      CaptureProblem.locationDenied => l10n.photoLocationDenied,
      CaptureProblem.locationBlocked => l10n.photoLocationBlocked,
      CaptureProblem.locationOff => l10n.photoLocationOff,
      CaptureProblem.locationUnavailable => l10n.photoLocationUnavailable,
      CaptureProblem.cameraUnavailable => l10n.photoCameraUnavailable,
      CaptureProblem.tooLarge => l10n.uploadTooLarge,
    };

/// The words for a photo the API refused for where or when it was taken;
/// null for any other refusal.
String? photoRefusalText(AppLocalizations l10n, ApiException failure) {
  switch (failure.code) {
    case ApiErrorCode.photoTooFarFromFacility:
      final details = failure.details;
      final distance = details?['distance_m'] ?? details?['distance_metres'];
      return distance is num
          ? l10n.errPhotoTooFarDistance(distance.round())
          : l10n.errPhotoTooFar;
    case ApiErrorCode.photoTooOld:
      return l10n.errPhotoTooOld;
    default:
      return null;
  }
}

/// Why a photo could not be taken, and the way out: the phone's settings
/// when only they can turn location back on.
class CaptureProblemBanner extends ConsumerWidget {
  const CaptureProblemBanner({required this.problem, super.key});

  final CaptureProblem problem;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final settings =
        problem == CaptureProblem.locationBlocked ||
        problem == CaptureProblem.locationOff ||
        problem == CaptureProblem.locationDenied;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppBanner(
          tone: StatusTone.danger,
          icon: settings ? Icons.location_off_outlined : null,
          message: captureProblemText(l10n, problem),
        ),
        if (settings)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextAction(
              label: l10n.photoOpenSettings,
              onPressed: () => ref.read(photoCaptureProvider).openSettings(),
            ),
          ),
        const Gap.sm(),
      ],
    );
  }
}
