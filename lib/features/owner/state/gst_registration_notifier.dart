import 'package:app/core/api/api_exception.dart';
import 'package:app/core/api/idempotent_attempt.dart';
import 'package:app/core/providers.dart';
import 'package:app/features/owner/data/models/gst_registration.dart';
import 'package:app/features/owner/data/owner_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final addGstRegistrationProvider =
    NotifierProvider.autoDispose<AddGstRegistrationNotifier, bool>(
      AddGstRegistrationNotifier.new,
    );

/// Sends a GSTIN to be checked against the GST records. The state is true
/// while the request is in flight, so a second tap sends nothing.
///
/// The check is billed: one idempotency key per attempt, reused when the
/// same GSTIN is sent again after a lost answer.
class AddGstRegistrationNotifier extends AutoDisposeNotifier<bool> {
  late final IdempotentAttempt _attempt = IdempotentAttempt(
    newKey: ref.read(idempotencyKeyFactoryProvider),
    wait: ref.read(retryDelayProvider),
  );
  String? _sent;

  @override
  bool build() => false;

  /// The registration the API made; null when a request is already in
  /// flight. Throws the API's [ApiException] when it refused.
  Future<GstRegistration?> add(String gstin) async {
    if (state) return null;
    if (gstin != _sent) _attempt.reset();
    _sent = gstin;
    state = true;
    try {
      final repository = ref.read(ownerRepositoryProvider);
      return await _attempt.run(
        (key) =>
            repository.addGstRegistration(gstin: gstin, idempotencyKey: key),
      );
    } finally {
      state = false;
    }
  }
}
