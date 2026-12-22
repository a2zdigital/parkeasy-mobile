import 'package:freezed_annotation/freezed_annotation.dart';

/// What a facility's gate is for: vehicles come in, go out, or both.
@JsonEnum(valueField: 'wire')
enum GateType {
  entry('entry'),
  exit('exit'),
  both('both'),

  /// A value this version of the app does not know.
  unknown('unknown');

  const GateType(this.wire);

  /// The value as the API writes it.
  final String wire;

  /// The types an owner can choose.
  static const List<GateType> choosable = [entry, exit, both];
}
