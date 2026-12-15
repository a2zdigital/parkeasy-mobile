import 'package:freezed_annotation/freezed_annotation.dart';

/// How the API approves a facility: at once ([low]), at once with a
/// probation ([medium]), or after a staff review ([high]). The API decides
/// it; the app only explains it.
@JsonEnum(valueField: 'wire')
enum ApprovalTier {
  low('low'),
  medium('medium'),
  high('high');

  const ApprovalTier(this.wire);

  /// The value as the API writes it.
  final String wire;
}
