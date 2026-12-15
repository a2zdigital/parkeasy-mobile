import 'package:freezed_annotation/freezed_annotation.dart';

/// A vehicle's size, as the API decides it from the RC (or the customer
/// chose when the RC could not tell). Cars are ordered: a space that takes
/// an SUV also takes a sedan and a compact; the server applies that rule.
///
/// [unknown] stands for a value the API added after this app was built.
@JsonEnum(valueField: 'wire')
enum VehicleSize {
  twoWheeler('two_wheeler'),
  threeWheeler('three_wheeler'),
  compact('compact'),
  sedan('sedan'),
  suv('suv'),
  large('large'),
  unknown('unknown');

  const VehicleSize(this.wire);

  /// The value as the API writes it.
  final String wire;

  /// The sizes a car pool can be limited to.
  static const carSizes = [compact, sedan, suv, large];

  /// The size the API writes as [wire], or [unknown]; null for null.
  static VehicleSize? fromWire(Object? wire) {
    if (wire == null) return null;
    for (final size in values) {
      if (size.wire == wire) return size;
    }
    return unknown;
  }
}
