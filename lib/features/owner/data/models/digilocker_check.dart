import 'package:freezed_annotation/freezed_annotation.dart';

part 'digilocker_check.freezed.dart';
part 'digilocker_check.g.dart';

/// Where a DigiLocker check of the owner's Aadhaar stands.
///
/// [awaiting] means the owner has not finished in DigiLocker yet. Every other
/// known value is final. [unknown] stands for a value the API added after
/// this app was built; it is never taken as a result.
@JsonEnum(valueField: 'wire')
enum DigilockerStatus {
  awaiting('awaiting'),
  verified('verified'),
  notVerified('not_verified'),
  expired('expired'),
  denied('denied'),
  unavailable('unavailable'),
  unknown('unknown');

  const DigilockerStatus(this.wire);

  /// The value as the API writes it.
  final String wire;

  /// Whether the check has ended.
  bool get isFinal => switch (this) {
    awaiting || unknown => false,
    _ => true,
  };
}

/// The state of one DigiLocker check. [aadhaarLast4] is the only part of the
/// Aadhaar number the server keeps.
@freezed
abstract class DigilockerCheck with _$DigilockerCheck {
  const factory DigilockerCheck({
    @JsonKey(unknownEnumValue: DigilockerStatus.unknown)
    required DigilockerStatus status,
    @JsonKey(name: 'aadhaar_last4') String? aadhaarLast4,
    @Default('') String message,
  }) = _DigilockerCheck;

  factory DigilockerCheck.fromJson(Map<String, dynamic> json) =>
      _$DigilockerCheckFromJson(json);
}
