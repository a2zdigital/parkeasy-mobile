import 'package:app/core/api/api_client.dart';
import 'package:app/core/api/api_error_code.dart';
import 'package:app/core/api/api_exception.dart';
import 'package:app/core/api/pagination.dart';
import 'package:app/core/providers.dart';
import 'package:app/features/parking_lot/data/models/parking_lot_summary.dart';
import 'package:app/features/search/data/models/location_suggestion.dart';
import 'package:app/features/search/data/models/parking_lot_marker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final searchRepositoryProvider = Provider<SearchRepository>(
  (ref) => SearchRepository(ref.watch(apiClientProvider)),
);

class SearchRepository {
  const SearchRepository(this._api);

  final ApiClient _api;

  /// Locations the customer can choose as the centre of a parking search.
  Future<List<LocationSuggestion>> searchLocations(String query) async {
    final response = await _api.get('/places/search', query: {'query': query});
    final data = response['data'];
    if (data is! List) {
      throw const ApiException(code: ApiErrorCode.unknown);
    }

    if (data.any((item) => item is! Map<String, dynamic>)) {
      throw const ApiException(code: ApiErrorCode.unknown);
    }

    try {
      return data
          .cast<Map<String, dynamic>>()
          .map(LocationSuggestion.fromJson)
          .toList();
    } on FormatException {
      throw const ApiException(code: ApiErrorCode.unknown);
    } on TypeError {
      throw const ApiException(code: ApiErrorCode.unknown);
    }
  }

  /// Bookable facilities around a point, nearest first.
  Future<NumberedPage<ParkingLotSummary>> near({
    required double latitude,
    required double longitude,
    required double radiusKm,
    String? vehicleType,
    DateTime? startAt,
    DateTime? endAt,
    int page = 1,
  }) async {
    final envelope = await _api.get(
      '/parking-lots',
      query: {
        'lat': latitude,
        'lng': longitude,
        'radius_km': radiusKm,
        'filter[vehicle_type]': vehicleType,
        // With a window, only facilities with a free space for all of it.
        if (startAt != null && endAt != null) ...{
          'start_at': startAt.toUtc().toIso8601String(),
          'end_at': endAt.toUtc().toIso8601String(),
        },
        'page': page,
      },
    );
    final data = envelope['data'];
    if (data is! List || data.any((item) => item is! Map)) {
      throw const ApiException(code: ApiErrorCode.unknown);
    }

    try {
      return NumberedPage.fromJson(envelope, ParkingLotSummary.fromJson);
    } on FormatException {
      throw const ApiException(code: ApiErrorCode.unknown);
    } on TypeError {
      throw const ApiException(code: ApiErrorCode.unknown);
    }
  }

  /// Bookable facilities inside a map's visible box, for its pins. The API
  /// refuses a box wider than 50 km corner to corner (422) and sends at
  /// most `meta.max_markers` of them.
  Future<MarkerResult> inBounds({
    required double north,
    required double south,
    required double east,
    required double west,
    String? vehicleType,
    DateTime? startAt,
    DateTime? endAt,
    RequestCancel? cancel,
  }) async {
    final envelope = await _api.get(
      '/parking-lots/map',
      cancel: cancel,
      query: {
        'north': north,
        'south': south,
        'east': east,
        'west': west,
        'filter[vehicle_type]': vehicleType,
        if (startAt != null && endAt != null) ...{
          'start_at': startAt.toUtc().toIso8601String(),
          'end_at': endAt.toUtc().toIso8601String(),
        },
      },
    );
    final data = envelope['data'];
    if (data is! List || data.any((item) => item is! Map)) {
      throw const ApiException(code: ApiErrorCode.unknown);
    }

    try {
      final meta = envelope['meta'];
      final markers = [
        for (final item in data)
          ParkingLotMarker.fromJson(Map<String, dynamic>.from(item as Map)),
      ];
      return MarkerResult(
        markers: markers,
        truncated: meta is Map && meta['truncated'] == true,
        maxMarkers: meta is Map && meta['max_markers'] is num
            ? (meta['max_markers'] as num).toInt()
            : markers.length,
      );
    } on FormatException {
      throw const ApiException(code: ApiErrorCode.unknown);
    } on TypeError {
      throw const ApiException(code: ApiErrorCode.unknown);
    }
  }
}
