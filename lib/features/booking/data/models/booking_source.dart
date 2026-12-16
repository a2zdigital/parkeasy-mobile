import 'package:freezed_annotation/freezed_annotation.dart';

/// Where a booking came from: the app, or a walk-in parked at the gate by
/// the owner or an attendant.
///
/// [unknown] stands for a value the API added after this app was built.
@JsonEnum(valueField: 'wire')
enum BookingSource {
  app('app'),
  walkIn('walk_in'),
  unknown('unknown');

  const BookingSource(this.wire);

  /// The value as the API writes it.
  final String wire;
}
