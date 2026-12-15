import 'package:app/core/api/json_converters.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'digilocker_start.freezed.dart';
part 'digilocker_start.g.dart';

/// Whether a DigiLocker check of the owner's Aadhaar could begin.
///
/// [unknown] stands for a value the API added after this app was built.
@JsonEnum(valueField: 'wire')
enum DigilockerStartStatus {
  started('started'),
  unavailable('unavailable'),
  unknown('unknown');

  const DigilockerStartStatus(this.wire);

  /// The value as the API writes it.
  final String wire;
}

/// The answer to starting a DigiLocker check. When [status] is
/// [DigilockerStartStatus.started], the owner signs in to DigiLocker at
/// [authorizeUrl] and the app follows [verificationId].
@freezed
abstract class DigilockerStart with _$DigilockerStart {
  const factory DigilockerStart({
    @JsonKey(unknownEnumValue: DigilockerStartStatus.unknown)
    required DigilockerStartStatus status,
    String? verificationId,
    String? authorizeUrl,
    @UtcDateTimeConverter() DateTime? expiresAt,
    @Default('') String message,
  }) = _DigilockerStart;

  factory DigilockerStart.fromJson(Map<String, dynamic> json) =>
      _$DigilockerStartFromJson(json);
}
