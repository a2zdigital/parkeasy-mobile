/// What India Post data says about a pincode, to fill in an address.
class PincodeDetails {
  const PincodeDetails({
    required this.pincode,
    required this.state,
    required this.district,
    required this.cities,
  });

  factory PincodeDetails.fromJson(Map<String, dynamic> json) => PincodeDetails(
    pincode: json['pincode'] as String,
    state: json['state'] as String?,
    district: json['district'] as String?,
    cities: [
      if (json['cities'] case final List<dynamic> list)
        for (final city in list)
          if (city is String && city.trim().isNotEmpty) city,
    ],
  );

  final String pincode;

  /// One of the states the API lists; null when it could not tell.
  final String? state;
  final String? district;

  /// The district first, then the post offices: the city choices.
  final List<String> cities;
}
