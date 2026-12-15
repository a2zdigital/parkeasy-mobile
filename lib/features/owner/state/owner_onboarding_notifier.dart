import 'package:app/core/api/api_error_code.dart';
import 'package:app/core/api/api_exception.dart';
import 'package:app/core/validation/identity_numbers.dart';
import 'package:app/features/auth/state/session_controller.dart';
import 'package:app/features/auth/state/session_state.dart';
import 'package:app/features/booking/state/create_booking_notifier.dart';
import 'package:app/features/owner/data/models/gst_registration.dart';
import 'package:app/features/owner/data/models/owner_bank_account.dart';
import 'package:app/features/owner/data/models/owner_document.dart';
import 'package:app/features/owner/data/models/owner_onboarding.dart';
import 'package:app/features/owner/data/models/owner_upi_id.dart';
import 'package:app/features/owner/data/models/parking_owner.dart';
import 'package:app/features/owner/data/owner_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final ownerOnboardingProvider =
    AsyncNotifierProvider.autoDispose<
      OwnerOnboardingNotifier,
      OwnerOnboardingState
    >(OwnerOnboardingNotifier.new);

/// What the form starts with: the account's name, and what an earlier
/// application left on file. Numbers the API masks (PAN, account number,
/// UPI ID) are only shown, never filled in.
class OnboardingPrefill {
  const OnboardingPrefill({
    this.application,
    this.fullName = '',
    this.businessName = '',
    this.accountHolderName = '',
    this.ifsc = '',
    this.gstin = '',
    this.panOnFile,
    this.accountOnFile,
    this.upiOnFile,
  });

  /// Null when the owner has not applied yet.
  final ParkingOwner? application;
  final String fullName;
  final String businessName;
  final String accountHolderName;
  final String ifsc;
  final String gstin;

  /// Masked numbers already sent, such as `XXXXXX234F`.
  final String? panOnFile;
  final String? accountOnFile;
  final String? upiOnFile;
}

class OwnerOnboardingState {
  const OwnerOnboardingState({
    required this.prefill,
    this.isSubmitting = false,
    this.result,
    this.fieldErrors = const {},
    this.failure,
  });

  final OnboardingPrefill prefill;
  final bool isSubmitting;

  /// The answer to the last submit, with each field's check.
  final OwnerOnboardingResult? result;

  /// The API's refusals by its field name (`pan`, `bank_account.ifsc`…).
  final Map<String, String> fieldErrors;

  /// A refusal that is not about a field.
  final ApiException? failure;

  OwnerOnboardingState copyWith({
    bool? isSubmitting,
    OwnerOnboardingResult? result,
    Map<String, String>? fieldErrors,
    ApiException? failure,
    bool clearFailure = false,
  }) => OwnerOnboardingState(
    prefill: prefill,
    isSubmitting: isSubmitting ?? this.isSubmitting,
    result: result ?? this.result,
    fieldErrors: fieldErrors ?? this.fieldErrors,
    failure: clearFailure ? null : failure ?? this.failure,
  );
}

/// The single owner-details screen: everything is sent at once, and the
/// API answers with each field's check.
class OwnerOnboardingNotifier
    extends AutoDisposeAsyncNotifier<OwnerOnboardingState> {
  /// The same for every retry of one attempt; a new one after an answer.
  String? _key;

  @override
  Future<OwnerOnboardingState> build() async {
    final repository = ref.watch(ownerRepositoryProvider);
    final name = switch (ref.read(sessionControllerProvider)) {
      SignedIn(:final user) => user.name ?? '',
      _ => '',
    };
    ParkingOwner? application;
    try {
      application = await repository.application();
    } on ApiException catch (failure) {
      if (failure.code != ApiErrorCode.ownerProfileNotFound) rethrow;
    }
    if (application == null) {
      return OwnerOnboardingState(prefill: OnboardingPrefill(fullName: name));
    }

    // What was sent before. Each is optional: one that cannot be read
    // leaves its field empty rather than blocking the form.
    Future<T?> optional<T>(Future<T?> Function() read) async {
      try {
        return await read();
      } on ApiException {
        return null;
      }
    }

    final bank = await optional<OwnerBankAccount>(repository.bankAccount);
    final upi = await optional<OwnerUpiId>(repository.upiId);
    final gst = await optional<List<GstRegistration>>(
      repository.gstRegistrations,
    );
    final documents = await optional<List<OwnerDocument>>(repository.documents);
    final pan = documents
        ?.where(
          (document) =>
              document.type == OwnerDocumentType.identity &&
              IdentityNumbers.isStoredAs(
                IdentityCardKind.pan,
                document.documentNumber,
              ),
        )
        .lastOrNull;

    return OwnerOnboardingState(
      prefill: OnboardingPrefill(
        application: application,
        fullName: name,
        businessName: application.businessName == name
            ? ''
            : application.businessName,
        accountHolderName: bank?.accountHolderName ?? '',
        ifsc: bank?.ifsc ?? '',
        gstin: gst?.firstOrNull?.gstin ?? '',
        panOnFile: pan?.documentNumber,
        accountOnFile: bank?.accountNumberMasked,
        upiOnFile: upi?.upiIdMasked,
      ),
    );
  }

  /// Sends the form. The result, field errors or failure are kept in the
  /// state for the screen.
  Future<void> submit(OwnerOnboardingInput input) async {
    final current = state.valueOrNull;
    if (current == null || current.isSubmitting) return;

    final key = _key ??= ref.read(idempotencyKeyFactoryProvider)();
    state = AsyncData(
      current.copyWith(
        isSubmitting: true,
        fieldErrors: const {},
        clearFailure: true,
      ),
    );
    try {
      final result = await ref
          .read(ownerRepositoryProvider)
          .submitOnboarding(input, idempotencyKey: key);
      _key = null;
      state = AsyncData(
        OwnerOnboardingState(prefill: current.prefill, result: result),
      );
    } on ApiException catch (failure) {
      // A lost or failed answer is retried with the same key; anything
      // the API decided starts a new attempt.
      if (!failure.isTransient) _key = null;
      final fields = failure.code == ApiErrorCode.validationFailed
          ? {
              for (final entry in failure.fieldErrors.entries)
                if (entry.value.isNotEmpty) entry.key: entry.value.first,
            }
          : const <String, String>{};
      state = AsyncData(
        OwnerOnboardingState(
          prefill: current.prefill,
          result: current.result,
          fieldErrors: fields,
          failure: fields.isEmpty ? failure : null,
        ),
      );
    }
  }

  /// Forgets the API's refusal of [field] once the owner changes it.
  void clearFieldError(String field) {
    final current = state.valueOrNull;
    if (current == null || !current.fieldErrors.containsKey(field)) return;
    state = AsyncData(
      current.copyWith(fieldErrors: {...current.fieldErrors}..remove(field)),
    );
  }
}
