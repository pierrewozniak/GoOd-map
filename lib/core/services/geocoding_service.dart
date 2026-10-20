import 'dart:convert';

import 'package:http/http.dart' as http;

class GeocodingResult {
  const GeocodingResult({
    required this.latitude,
    required this.longitude,
    required this.label,
  });

  final double latitude;
  final double longitude;
  final String label;
}

/// Convertit un nom de lieu en coordonnées via Nominatim (OpenStreetMap).
class GeocodingService {
  GeocodingService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  /// Retourne null si le lieu est introuvable.
  Future<GeocodingResult?> geocode(String place) async {
    final uri = Uri.https('nominatim.openstreetmap.org', '/search', {
      'q': place,
      'format': 'jsonv2',
      'limit': '1',
      'countrycodes': 'fr',
      'accept-language': 'fr',
    });

    final response = await _client
        .get(uri)
        .timeout(const Duration(seconds: 10));

    if (response.statusCode != 200) {
      throw const GeocodingException();
    }

    final results = jsonDecode(response.body) as List<dynamic>;

    if (results.isEmpty) {
      return null;
    }

    final first = results.first as Map<String, dynamic>;

    return GeocodingResult(
      latitude: double.parse(first['lat'] as String),
      longitude: double.parse(first['lon'] as String),
      label: (first['display_name'] as String?) ?? place,
    );
  }
}

class GeocodingException implements Exception {
  const GeocodingException();
}
