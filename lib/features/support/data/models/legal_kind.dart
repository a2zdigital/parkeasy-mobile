import 'package:freezed_annotation/freezed_annotation.dart';

/// Which legal document. [unknown] stands for a kind added to the API after
/// this app was built.
@JsonEnum(valueField: 'wire')
enum LegalKind {
  privacyPolicy('privacy_policy'),
  termsConditions('terms_conditions'),
  unknown('unknown');

  const LegalKind(this.wire);

  /// The value as the API writes it, and the last part of its path.
  final String wire;
}
