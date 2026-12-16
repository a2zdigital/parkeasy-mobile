import 'package:app/features/parking_lot/data/models/parking_photo.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'amenity.freezed.dart';
part 'amenity.g.dart';

/// Something a facility offers, such as CCTV or a covered roof, with the
/// owner's photos of it (none, or up to a few), in display order.
@freezed
abstract class Amenity with _$Amenity {
  const factory Amenity({
    required String code,
    required String name,
    @Default(<ParkingPhoto>[]) List<ParkingPhoto> photos,
  }) = _Amenity;

  factory Amenity.fromJson(Map<String, dynamic> json) =>
      _$AmenityFromJson(json);

  /// Reads the API's list. An older API sent each amenity as an object
  /// without photos, and some lists send only the code; both are read.
  static List<Amenity> listFromJson(Object? json) => [
    if (json is List)
      for (final item in json)
        if (item is Map)
          Amenity.fromJson(Map<String, dynamic>.from(item))
        else if (item is String)
          Amenity(code: item, name: item),
  ];
}
