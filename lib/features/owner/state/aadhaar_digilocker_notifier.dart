import 'dart:async';

import 'package:app/core/api/api_error_code.dart';
import 'package:app/core/api/api_exception.dart';
import 'package:app/core/api/idempotent_attempt.dart';
import 'package:app/core/platform/external_link_opener.dart';
import 'package:app/core/providers.dart';
import 'package:app/features/owner/data/models/digilocker_check.dart';
import 'package:app/features/owner/data/models/digilocker_start.dart';
import 'package:app/features/owner/data/owner_repository.dart';
import 'package:app/features/owner/state/owner_documents_notifier.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final aadhaarDigilockerProvider =
    NotifierProvider.autoDispose<
      AadhaarDigilockerNotifier,
      AadhaarDigilockerState
    >(AadhaarDigilockerNotifier.new);

/// Waits between checks of a DigiLocker verification. Overridden in tests so
/// they do not wait in real time.
final digilockerPollDelayProvider = Provider<Future<void> Function(Duration)>(
  (ref) => Future<void>.delayed,
);

enum DigilockerStage {
  /// The consent is shown; nothing has been sent.
  consent,

  /// Asking the API to start the check.
  starting,

  /// DigiLocker is open in the browser; the app asks the API for the result.
  waiting,

  /// DigiLocker confirmed the Aadhaar in the owner's name.
  verified,

  /// The name on the Aadhaar did not match: staff review the card.
  notVerified,

  /// The DigiLocker session ran out before the owner finished.
  expired,

  /// The owner did not allow DigiLocker to share the Aadhaar.
  denied,

  /// DigiLocker cannot be used now: staff check the card by hand.
  unavailable,
}

class AadhaarDigilockerState {
  const AadhaarDigilockerState({
    this.stage = DigilockerStage.consent,
    this.consent = false,
    this.consentMissing = false,
    this.isChecking = false,
    this.openFailed = false,
    this.authorizeUrl,
    this.aadhaarLast4,
    this.failure,
  });

  final DigilockerStage stage;

  /// Whether the owner ticked the consent.
  final bool consent;

  /// The owner tried to go on without ticking the consent.
  final bool consentMissing;

  /// The app is still asking for the result on its own.
  final bool isChecking;

  /// The browser could not be opened.
  final bool openFailed;
  final Uri? authorizeUrl;

  /// The last 4 digits of the verified Aadhaar, when DigiLocker sent them.
  final String? aadhaarLast4;

  /// Why the check could not be started.
  final ApiException? failure;

  bool get isFinal => switch (stage) {
    DigilockerStage.consent ||
    DigilockerStage.starting ||
    DigilockerStage.waiting => false,
    _ => true,
  };

  /// Expired and denied can be started again.
  bool get canRetry =>
      stage == DigilockerStage.expired || stage == DigilockerStage.denied;

  AadhaarDigilockerState copyWith({
    DigilockerStage? stage,
    bool? consent,
    bool? consentMissing,
    bool? isChecking,
    bool? openFailed,
    String? aadhaarLast4,
  }) => AadhaarDigilockerState(
    stage: stage ?? this.stage,
    consent: consent ?? this.consent,
    consentMissing: consentMissing ?? this.consentMissing,
    isChecking: isChecking ?? this.isChecking,
    openFailed: openFailed ?? this.openFailed,
    authorizeUrl: authorizeUrl,
    aadhaarLast4: aadhaarLast4 ?? this.aadhaarLast4,
  );
}

/// Verifies the owner's Aadhaar with DigiLocker: with the owner's consent the
/// API starts a check, the owner signs in to DigiLocker in the browser, and
/// the app asks the API for the result every few seconds while the screen is
/// open, again when the app comes back to the foreground, and when the owner
/// says they have finished. Only the API's answer is a result.
class AadhaarDigilockerNotifier
    extends AutoDisposeNotifier<AadhaarDigilockerState> {
  static const Duration pollInterval = Duration(seconds: 3);

  /// Two minutes of checking at [pollInterval].
  static const int pollAttempts = 40;

  String? _verificationId;
  bool _disposed = false;

  /// Starting a check is billed: one key per attempt, reused on a retry.
  late final IdempotentAttempt _attempt = IdempotentAttempt(
    newKey: ref.read(idempotencyKeyFactoryProvider),
    wait: ref.read(retryDelayProvider),
  );

  /// Each round of checking has a number; a newer round ends an older one.
  int _round = 0;

  @override
  AadhaarDigilockerState build() {
    _disposed = false;
    ref.onDispose(() => _disposed = true);
    return const AadhaarDigilockerState();
  }

  void setConsent(bool value) => _set(
    state.copyWith(
      consent: value,
      consentMissing: state.consentMissing && !value,
    ),
  );

  /// Starts the check and opens DigiLocker. Nothing is sent without consent.
  Future<void> start() async {
    if (state.stage == DigilockerStage.starting ||
        state.stage == DigilockerStage.waiting) {
      return;
    }
    if (!state.consent) {
      _set(state.copyWith(consentMissing: true));
      return;
    }
    _verificationId = null;
    _set(
      AadhaarDigilockerState(
        stage: DigilockerStage.starting,
        consent: state.consent,
      ),
    );

    final DigilockerStart reply;
    try {
      final repository = ref.read(ownerRepositoryProvider);
      reply = await _attempt.run(
        (key) => repository.startAadhaarDigilocker(idempotencyKey: key),
      );
    } on ApiException catch (failure) {
      _set(AadhaarDigilockerState(consent: state.consent, failure: failure));
      return;
    }
    if (_disposed) return;

    final url = Uri.tryParse(reply.authorizeUrl ?? '');
    final id = reply.verificationId;
    if (reply.status != DigilockerStartStatus.started ||
        id == null ||
        url == null ||
        url.scheme != 'https') {
      // Nothing to sign in to: the card is checked by a person.
      await _finish(
        const DigilockerCheck(status: DigilockerStatus.unavailable),
      );
      return;
    }

    _verificationId = id;
    _set(
      AadhaarDigilockerState(
        stage: DigilockerStage.waiting,
        consent: true,
        authorizeUrl: url,
      ),
    );
    await openDigilocker();
    if (_disposed) return;
    unawaited(_poll());
  }

  /// Opens the DigiLocker page (again).
  Future<void> openDigilocker() async {
    final url = state.authorizeUrl;
    if (state.stage != DigilockerStage.waiting || url == null) return;
    final opened = await ref.read(externalLinkOpenerProvider).open(url);
    if (_disposed || state.stage != DigilockerStage.waiting) return;
    _set(state.copyWith(openFailed: !opened));
  }

  /// "I've finished in DigiLocker", and the app back in the foreground: ask
  /// at once, then keep asking for a while.
  void checkNow() {
    if (state.stage != DigilockerStage.waiting) return;
    unawaited(_poll());
  }

  /// After an expired or refused check: back to the consent.
  void retry() {
    if (!state.canRetry) return;
    _verificationId = null;
    _set(AadhaarDigilockerState(consent: state.consent));
  }

  Future<void> _poll() async {
    final id = _verificationId;
    if (id == null) return;
    final round = ++_round;
    bool current() =>
        !_disposed && round == _round && state.stage == DigilockerStage.waiting;

    _set(state.copyWith(isChecking: true));
    final repository = ref.read(ownerRepositoryProvider);
    final wait = ref.read(digilockerPollDelayProvider);

    for (var attempt = 1; attempt <= pollAttempts; attempt++) {
      try {
        final check = await repository.aadhaarDigilockerStatus(id);
        if (!current()) return;
        if (check.status.isFinal) {
          await _finish(check);
          return;
        }
      } on ApiException catch (failure) {
        if (!current()) return;
        if (failure.code == ApiErrorCode.notFound) {
          // The server no longer knows this check: start again.
          await _finish(
            const DigilockerCheck(status: DigilockerStatus.expired),
          );
          return;
        }
        // A lost connection or a busy server is not an answer: keep asking.
      }
      if (attempt < pollAttempts) {
        await wait(pollInterval);
        if (!current()) return;
      }
    }
    _set(state.copyWith(isChecking: false));
  }

  Future<void> _finish(DigilockerCheck check) async {
    final stage = switch (check.status) {
      DigilockerStatus.verified => DigilockerStage.verified,
      DigilockerStatus.notVerified => DigilockerStage.notVerified,
      DigilockerStatus.expired => DigilockerStage.expired,
      DigilockerStatus.denied => DigilockerStage.denied,
      _ => DigilockerStage.unavailable,
    };
    _round++;
    _set(
      AadhaarDigilockerState(
        stage: stage,
        consent: state.consent,
        aadhaarLast4: check.aadhaarLast4,
      ),
    );
    // The card's status may have changed on the server.
    if (!_disposed) await ref.read(ownerDocumentsProvider.notifier).reload();
  }

  void _set(AadhaarDigilockerState next) {
    if (!_disposed) state = next;
  }
}
