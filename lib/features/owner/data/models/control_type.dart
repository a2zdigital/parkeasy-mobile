import 'package:freezed_annotation/freezed_annotation.dart';

/// Why the owner may list a facility: they own it, rent it, or a society,
/// company or association authorises them. It decides which property
/// document is expected.
@JsonEnum(valueField: 'wire')
enum ControlType {
  own('own'),
  rent('rent'),
  authorised('authorised');

  const ControlType(this.wire);

  /// The value as the API writes it.
  final String wire;
}
