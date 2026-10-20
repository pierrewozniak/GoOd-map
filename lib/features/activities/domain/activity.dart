class Activity {
  const Activity({
    required this.id,
    required this.name,
    required this.latitude,
    required this.longitude,
    this.description = '',
    this.address = '',
    this.city = '',
    this.categories = const [],
    this.accessibility = const [],
    this.website,
    this.distanceKm,
    this.phone,
    this.openingHours,
    this.wikipedia,
    this.imageUrl,
  });

  final String id;
  final String name;
  final String description;
  final String address;
  final String city;
  final double latitude;
  final double longitude;
  final List<String> categories;
  final List<String> accessibility;
  final String? website;
  final double? distanceKm;
  final String? phone;
  final String? openingHours;

  /// Référence Wikipedia au format OSM, ex. « fr:Palais des Beaux-Arts de Lille ».
  final String? wikipedia;
  final String? imageUrl;

  factory Activity.fromJson(Map<String, dynamic> json) {
    return Activity(
      id: json['id'] as String,
      name: json['name'] as String,
      description: (json['description'] as String?) ?? '',
      address: (json['address'] as String?) ?? '',
      city: (json['city'] as String?) ?? '',
      latitude: (json['latitude'] as num).toDouble(),
      longitude: (json['longitude'] as num).toDouble(),
      categories: List<String>.from(json['categories'] as List? ?? const []),
      accessibility:
          List<String>.from(json['accessibility'] as List? ?? const []),
      website: json['website'] as String?,
      distanceKm: (json['distance_km'] as num?)?.toDouble(),
      phone: json['phone'] as String?,
      openingHours: json['opening_hours'] as String?,
      wikipedia: json['wikipedia'] as String?,
      imageUrl: json['image_url'] as String?,
    );
  }

  Activity withDistance(double distanceKm) {
    return Activity(
      id: id,
      name: name,
      description: description,
      address: address,
      city: city,
      latitude: latitude,
      longitude: longitude,
      categories: categories,
      accessibility: accessibility,
      website: website,
      distanceKm: distanceKm,
      phone: phone,
      openingHours: openingHours,
      wikipedia: wikipedia,
      imageUrl: imageUrl,
    );
  }
}
