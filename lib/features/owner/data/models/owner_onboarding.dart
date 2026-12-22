import 'package:app/features/owner/data/models/parking_owner.dart';

/// Where the owner's details stand after they were sent.
enum OnboardingStatus {
  /// Approved at once: the owner can add a facility.
  approved('approved'),

  /// Saved and being confirmed in the background; nothing to fix.
  pending('pending'),

  /// At least one field failed its check: the owner corrects it.
  needsAttention('needs_attention'),
  unknown('unknown');

  const OnboardingStatus(this.wire);

  final String wire;

  static OnboardingStatus fromWire(Object? wire) =>
      values.where((status) => status.wire == wire).firstOrNull ?? unknown;
}

/// What the check of one field found.
enum FieldCheckStatus {
  verified('verified'),

  /// The owner must correct it.
  failed('failed'),

  /// Waiting for the service or a person; nothing for the owner to do.
  pending('pending'),
  notProvided('not_provided'),
  unknown('unknown');

  const FieldCheckStatus(this.wire);

  final String wire;

  static FieldCheckStatus fromWire(Object? wire) =>
      values.where((status) => status.wire == wire).firstOrNull ?? unknown;
}

/// The checked fields of the owner-details form, by the API's name.
enum OnboardingField {
  pan('pan'),
  bankAccount('bank_account'),
  upiId('upi_id'),
  gstin('gstin');

  const OnboardingField(this.wire);

  final String wire;

  static OnboardingField? fromWire(Object? wire) =>
      values.where((field) => field.wire == wire).firstOrNull;
}

/// The result of one field's check. [message] is the API's own wording,
/// shown as given; [messageKey] is for the app's wording, when it has one.
class OnboardingFieldResult {
  const OnboardingFieldResult({
    required this.field,
    required this.status,
    this.messageKey = '',
    this.message = '',
  });

  factory OnboardingFieldResult.fromJson(Map<String, dynamic> json) =>
      OnboardingFieldResult(
        field: OnboardingField.fromWire(json['field']),
        status: FieldCheckStatus.fromWire(json['status']),
        messageKey: json['message_key'] as String? ?? '',
        message: json['message'] as String? ?? '',
      );

  /// Null for a field this version of the app does not know.
  final OnboardingField? field;
  final FieldCheckStatus status;
  final String messageKey;
  final String message;
}

/// Something optional the API suggests next, such as Aadhaar via DigiLocker.
class OnboardingSuggestion {
  const OnboardingSuggestion({required this.item, required this.via});

  final String item;
  final String via;

  bool get isAadhaarDigilocker => item == 'aadhaar' && via == 'digilocker';
}

/// The answer to `POST /owner/onboarding`.
class OwnerOnboardingResult {
  const OwnerOnboardingResult({
    required this.status,
    required this.application,
    this.fields = const [],
    this.optional = const [],
  });

  factory OwnerOnboardingResult.fromJson(Map<String, dynamic> json) {
    final fields = json['fields'];
    final optional = json['optional'];
    return OwnerOnboardingResult(
      status: OnboardingStatus.fromWire(json['status']),
      application: ParkingOwner.fromJson(
        Map<String, dynamic>.from(json['application'] as Map),
      ),
      fields: [
        if (fields is List)
          for (final item in fields)
            if (item is Map)
              OnboardingFieldResult.fromJson(Map<String, dynamic>.from(item)),
      ],
      optional: [
        if (optional is List)
          for (final item in optional)
            if (item is Map && item['item'] is String && item['via'] is String)
              OnboardingSuggestion(
                item: item['item'] as String,
                via: item['via'] as String,
              ),
      ],
    );
  }

  final OnboardingStatus status;
  final ParkingOwner application;
  final List<OnboardingFieldResult> fields;
  final List<OnboardingSuggestion> optional;

  OnboardingFieldResult? resultFor(OnboardingField field) =>
      fields.where((result) => result.field == field).firstOrNull;

  /// The owner can move on: approved, or confirmed in the background.
  bool get canContinue =>
      status == OnboardingStatus.approved || status == OnboardingStatus.pending;
}

/// Everything the owner-details screen sends, in one request.
class OwnerOnboardingInput {
  const OwnerOnboardingInput({
    required this.fullName,
    required this.pan,
    required this.accountNumber,
    required this.accountNumberConfirmation,
    required this.ifsc,
    this.businessName,
    this.dateOfBirth,
    this.nameOnPan,
    this.accountHolderName,
    this.upiId,
    this.gstin,
  });

  final String fullName;

  /// Null for an individual: the API uses the full name.
  final String? businessName;
  final String pan;

  /// `YYYY-MM-DD`; optional, it helps the PAN check.
  final String? dateOfBirth;
  final String? nameOnPan;

  /// Null to use the full name.
  final String? accountHolderName;
  final String accountNumber;
  final String accountNumberConfirmation;
  final String ifsc;
  final String? upiId;
  final String? gstin;

  Map<String, Object?> toJson() => {
    'full_name': fullName,
    'business_name': businessName,
    'pan': pan,
    'date_of_birth': ?dateOfBirth,
    'name_on_pan': ?nameOnPan,
    'bank_account': {
      'account_holder_name': ?accountHolderName,
      'account_number': accountNumber,
      'account_number_confirmation': accountNumberConfirmation,
      'ifsc': ifsc,
    },
    'upi_id': ?upiId,
    'gstin': ?gstin,
  };
}
