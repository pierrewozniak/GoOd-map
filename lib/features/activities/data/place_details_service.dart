import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../core/config/google_places_config.dart';
import '../domain/activity.dart';
import '../domain/opening_hours.dart';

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

/// Repli gratuit : OpenStreetMap (déjà chargé), Wikipédia et Nominatim.
class OsmPlaceDetailsService implements PlaceDetailsService {
  OsmPlaceDetailsService({http.Client? client, DateTime Function()? clock})
      : _client = client ?? http.Client(),
        _clock = clock ?? DateTime.now;

  final http.Client _client;
  final DateTime Function() _clock;

  @override
  Future<PlaceDetails> fetch(Activity activity) async {
    final knownAddress = [activity.address, activity.city]
        .where((part) => part.isNotEmpty)
        .join(', ');

    final results = await Future.wait([
      knownAddress.isNotEmpty
          ? Future<String?>.value(knownAddress)
          : _reverseGeocode(activity),
      activity.imageUrl != null
          ? Future<String?>.value(activity.imageUrl)
          : _photo(activity),
    ]);

    return PlaceDetails(
      address: results[0],
      phone: activity.phone,
      openNow: OpeningHours.isOpenNow(activity.openingHours, _clock()),
      openingHours: activity.openingHours,
      photoUrl: results[1],
    );
  }

  Future<dynamic> _getJson(Uri uri) async {
    try {
      final response = await _client.get(uri).timeout(
            const Duration(seconds: 8),
          );

      if (response.statusCode != 200) {
        return null;
      }

      return jsonDecode(utf8.decode(response.bodyBytes));
    } catch (_) {
      return null;
    }
  }

  /// Adresse déduite de la position quand OpenStreetMap n'en renseigne pas.
  Future<String?> _reverseGeocode(Activity activity) async {
    final json = await _getJson(
      Uri.https('nominatim.openstreetmap.org', '/reverse', {
        'lat': '${activity.latitude}',
        'lon': '${activity.longitude}',
        'format': 'jsonv2',
        'zoom': '18',
        'accept-language': 'fr',
      }),
    );

    final address = (json as Map<String, dynamic>?)?['address']
        as Map<String, dynamic>?;

    if (address == null) {
      return null;
    }

    final street = [address['house_number'], address['road']]
        .whereType<String>()
        .join(' ');
    final city = [
      address['postcode'],
      address['city'] ?? address['town'] ?? address['village'],
    ].whereType<String>().join(' ');

    final result = [street, city].where((part) => part.isNotEmpty).join(', ');
    return result.isEmpty ? null : result;
  }

  Future<String?> _photo(Activity activity) async {
    final tagged = await _wikipediaPhoto(activity.wikipedia);

    return tagged ?? await _wikipediaPhotoByName(activity.name);
  }

  Future<String?> _wikipediaPhoto(String? reference) async {
    if (reference == null || !reference.contains(':')) {
      return null;
    }

    final separator = reference.indexOf(':');
    final language = reference.substring(0, separator);
    final title = reference.substring(separator + 1).replaceAll(' ', '_');

    final json = await _getJson(
      Uri.https(
        '$language.wikipedia.org',
        '/api/rest_v1/page/summary/${Uri.encodeComponent(title)}',
      ),
    );

    return ((json as Map<String, dynamic>?)?['thumbnail']
        as Map<String, dynamic>?)?['source'] as String?;
  }

  /// Cherche une page Wikipédia dont le titre correspond au nom du lieu.
  Future<String?> _wikipediaPhotoByName(String name) async {
    final json = await _getJson(
      Uri.https('fr.wikipedia.org', '/w/api.php', {
        'action': 'query',
        'generator': 'search',
        'gsrsearch': name,
        'gsrlimit': '3',
        'prop': 'pageimages',
        'piprop': 'thumbnail',
        'pithumbsize': '480',
        'format': 'json',
        'origin': '*',
      }),
    );

    final pages = ((json as Map<String, dynamic>?)?['query']
            as Map<String, dynamic>?)?['pages'] as Map<String, dynamic>?;

    if (pages == null) {
      return null;
    }

    final wanted = _normalize(name);
    final candidates = pages.values
        .cast<Map<String, dynamic>>()
        .toList()
      ..sort((a, b) => (a['index'] as int).compareTo(b['index'] as int));

    for (final page in candidates) {
      final title = _normalize(page['title'] as String);
      final thumbnail = (page['thumbnail'] as Map<String, dynamic>?)?['source'];

      if (thumbnail is String && (title.contains(wanted) || wanted.contains(title))) {
        return thumbnail;
      }
    }

    return null;
  }

  static String _normalize(String value) {
    return value
        .toLowerCase()
        .replaceAll(RegExp(r'[’`´]'), "'")
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }
}

class PlaceDetailsException implements Exception {
  const PlaceDetailsException();
}
