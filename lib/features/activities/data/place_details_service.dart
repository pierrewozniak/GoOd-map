import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../core/config/google_places_config.dart';
import '../domain/activity.dart';

class PlaceDetails {
  const PlaceDetails({
    this.address,
    this.phone,
    this.openNow,
    this.openingHours,
    this.photoUrl,
  });

  final String? address;
  final String? phone;

  /// null quand l'information n'est pas disponible.
  final bool? openNow;
  final String? openingHours;
  final String? photoUrl;
}

abstract class PlaceDetailsService {
  Future<PlaceDetails> fetch(Activity activity);

  /// Google Places si une clé est fournie, sinon OpenStreetMap + Wikipédia.
  factory PlaceDetailsService.create() {
    if (GooglePlacesConfig.isConfigured) {
      return GooglePlaceDetailsService(apiKey: GooglePlacesConfig.apiKey);
    }
    return OsmPlaceDetailsService();
  }
}

/// Google Places API (New) : adresse, téléphone, ouvert/fermé et photo.
class GooglePlaceDetailsService implements PlaceDetailsService {
  GooglePlaceDetailsService({required this.apiKey, http.Client? client})
      : _client = client ?? http.Client();

  final String apiKey;
  final http.Client _client;

  @override
  Future<PlaceDetails> fetch(Activity activity) async {
    final response = await _client
        .post(
          Uri.https('places.googleapis.com', '/v1/places:searchText'),
          headers: {
            'Content-Type': 'application/json',
            'X-Goog-Api-Key': apiKey,
            'X-Goog-FieldMask': 'places.formattedAddress,'
                'places.nationalPhoneNumber,'
                'places.currentOpeningHours.openNow,'
                'places.photos.name',
          },
          body: jsonEncode({
            'textQuery': [activity.name, activity.city]
                .where((part) => part.isNotEmpty)
                .join(' '),
            'languageCode': 'fr',
            'maxResultCount': 1,
            'locationBias': {
              'circle': {
                'center': {
                  'latitude': activity.latitude,
                  'longitude': activity.longitude,
                },
                'radius': 300.0,
              },
            },
          }),
        )
        .timeout(const Duration(seconds: 10));

    if (response.statusCode != 200) {
      throw const PlaceDetailsException();
    }

    final places = (jsonDecode(utf8.decode(response.bodyBytes))
            as Map<String, dynamic>)['places'] as List<dynamic>?;

    if (places == null || places.isEmpty) {
      throw const PlaceDetailsException();
    }

    final place = places.first as Map<String, dynamic>;
    final photos = place['photos'] as List<dynamic>?;

    return PlaceDetails(
      address: place['formattedAddress'] as String?,
      phone: place['nationalPhoneNumber'] as String?,
      openNow: (place['currentOpeningHours']
          as Map<String, dynamic>?)?['openNow'] as bool?,
      photoUrl: photos == null || photos.isEmpty
          ? null
          : await _photoUrl((photos.first as Map<String, dynamic>)['name']),
    );
  }

  Future<String?> _photoUrl(Object? photoName) async {
    if (photoName is! String) {
      return null;
    }

    final response = await _client
        .get(
          Uri.https('places.googleapis.com', '/v1/$photoName/media', {
            'maxWidthPx': '480',
            'skipHttpRedirect': 'true',
            'key': apiKey,
          }),
        )
        .timeout(const Duration(seconds: 10));

    if (response.statusCode != 200) {
      return null;
    }

    return (jsonDecode(response.body) as Map<String, dynamic>)['photoUri']
        as String?;
  }
}

/// Repli gratuit : données OpenStreetMap déjà chargées + photo Wikipédia.
class OsmPlaceDetailsService implements PlaceDetailsService {
  OsmPlaceDetailsService({http.Client? client})
      : _client = client ?? http.Client();

  final http.Client _client;

  @override
  Future<PlaceDetails> fetch(Activity activity) async {
    return PlaceDetails(
      address: [activity.address, activity.city]
          .where((part) => part.isNotEmpty)
          .join(', '),
      phone: activity.phone,
      openingHours: activity.openingHours,
      photoUrl: activity.imageUrl ?? await _wikipediaPhoto(activity.wikipedia),
    );
  }

  Future<String?> _wikipediaPhoto(String? reference) async {
    if (reference == null || !reference.contains(':')) {
      return null;
    }

    final separator = reference.indexOf(':');
    final language = reference.substring(0, separator);
    final title = reference.substring(separator + 1).replaceAll(' ', '_');

    try {
      final response = await _client
          .get(
            Uri.https(
              '$language.wikipedia.org',
              '/api/rest_v1/page/summary/${Uri.encodeComponent(title)}',
            ),
          )
          .timeout(const Duration(seconds: 8));

      if (response.statusCode != 200) {
        return null;
      }

      final json = jsonDecode(utf8.decode(response.bodyBytes))
          as Map<String, dynamic>;

      return (json['thumbnail'] as Map<String, dynamic>?)?['source']
          as String?;
    } catch (_) {
      return null;
    }
  }
}

class PlaceDetailsException implements Exception {
  const PlaceDetailsException();
}
