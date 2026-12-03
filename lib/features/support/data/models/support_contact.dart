import 'package:freezed_annotation/freezed_annotation.dart';

part 'support_contact.freezed.dart';
part 'support_contact.g.dart';

/// How to reach support, as the server configures it. Either may be
/// missing.
@freezed
abstract class SupportContact with _$SupportContact {
  const SupportContact._();

  const factory SupportContact({String? email, String? phone}) =
      _SupportContact;

  factory SupportContact.fromJson(Map<String, dynamic> json) =>
      _$SupportContactFromJson(json);

  /// The email address, or null when there is none to show.
  String? get emailAddress => _present(email);

  /// The phone number, or null when there is none to show.
  String? get phoneNumber => _present(phone);

  bool get isEmpty => emailAddress == null && phoneNumber == null;

  static String? _present(String? value) {
    final trimmed = value?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }
}
