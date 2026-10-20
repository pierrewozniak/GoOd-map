import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../domain/activity.dart';
import '../domain/search_criteria.dart';
import 'activity_repository.dart';
import 'sample_activity_repository.dart';

/// Recherche de lieux réels dans OpenStreetMap via l'API Overpass (sans clé).
class OverpassActivityRepository implements ActivityRepository {
  OverpassActivityRepository({http.Client? client})
      : _client = client ?? http.Client();

  /// Serveurs publics interrogés en parallèle : ils sont régulièrement
  /// saturés, lents ou limités à certaines origines.
  static const _endpoints = <String>[
    'https://overpass-api.de/api/interpreter',
    'https://overpass.kumi.systems/api/interpreter',
    'https://overpass.openstreetmap.fr/api/interpreter',
  ];

  static const _timeout = Duration(seconds: 60);
  static const _maxResults = 60;

  /// Centre d'intérêt -> tags OpenStreetMap correspondants.
  static const interestTags = <String, Map<String, List<String>>>{
    'Nature': {
      'leisure': ['park', 'nature_reserve', 'garden'],
    },
    'Animaux': {
      'tourism': ['zoo', 'aquarium'],
    },
    'Histoire': {
      'historic': [
        'castle',
        'monument',
        'ruins',
        'fort',
        'archaeological_site',
        'city_gate',
        'manor',
      ],
    },
    'Patrimoine': {
      'historic': ['building', 'church', 'monastery', 'citywalls'],
    },
    'Culture': {
      'amenity': ['arts_centre', 'library'],
      'tourism': ['gallery'],
    },
    'Musées': {
      'tourism': ['museum'],
    },
    'Sport': {
      'leisure': ['sports_centre', 'swimming_pool', 'stadium'],
    },
    'Gastronomie': {
      'amenity': ['marketplace'],
      'craft': ['brewery'],
    },
    'Spectacles': {
      'amenity': ['theatre', 'cinema', 'concert_hall'],
    },
    'Loisirs': {
      'tourism': ['attraction', 'theme_park'],
      'leisure': ['bowling_alley', 'miniature_golf'],
    },
    'Promenade': {
      'tourism': ['viewpoint'],
      'leisure': ['park', 'garden'],
    },
  };

  final http.Client _client;

  @override
  Future<List<Activity>> search(SearchCriteria criteria) async {
    final query = buildQuery(criteria);

    // La première réponse valide l'emporte ; on n'échoue que si toutes échouent.
    final result = Completer<List<Activity>>();
    var remaining = _endpoints.length;

    void fail() {
      if (--remaining == 0 && !result.isCompleted) {
        result.completeError(const ActivitySearchException());
      }
    }

    for (final endpoint in _endpoints) {
      _query(endpoint, query, criteria).then((activities) {
        if (!result.isCompleted) {
          result.complete(activities);
        }
      }, onError: (_) => fail());
    }

    return result.future;
  }

  Future<List<Activity>> _query(
    String endpoint,
    String query,
    SearchCriteria criteria,
  ) async {
    final response = await _client
        .post(Uri.parse(endpoint), body: {'data': query})
        .timeout(_timeout);

    if (response.statusCode != 200) {
      throw const ActivitySearchException();
    }

    final json =
        jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;

    return parse(json['elements'] as List<dynamic>, criteria);
  }

  static String buildQuery(SearchCriteria criteria) {
    final radiusMeters = criteria.radiusKm * 1000;
    final around = 'around:$radiusMeters,${criteria.latitude},${criteria.longitude}';
    final wheelchair = _wheelchairFilter(criteria.accessibility);
    final statements = StringBuffer();

    for (final interest in criteria.categories) {
      final tags = interestTags[interest];

      if (tags == null) {
        final term = _escapeRegex(interest);
        statements.writeln('nwr($around)["name"~"$term",i]$wheelchair;');
        continue;
      }

      for (final entry in tags.entries) {
        final values = entry.value.join('|');
        statements.writeln(
          'nwr($around)["${entry.key}"~"^($values)\$"]["name"]$wheelchair;',
        );
      }
    }

    return '[out:json][timeout:25];\n(\n$statements);\nout center tags $_maxResults;';
  }

  static String _wheelchairFilter(List<String> needs) {
    if (needs.contains('Fauteuil roulant')) {
      return '["wheelchair"~"^(yes|designated)\$"]';
    }

    if (needs.contains('Mobilité réduite') ||
        needs.contains('Difficulté à marcher')) {
      return '["wheelchair"~"^(yes|limited|designated)\$"]';
    }

    return '';
  }

  static String _escapeRegex(String value) {
    return value.replaceAllMapped(
      RegExp(r'[.*+?^${}()|[\]\\"]'),
      (match) => '\\${match[0]}',
    );
  }

  static List<Activity> parse(
    List<dynamic> elements,
    SearchCriteria criteria,
  ) {
    final seen = <String>{};
    final activities = <Activity>[];

    for (final element in elements) {
      final data = element as Map<String, dynamic>;
      final tags = Map<String, dynamic>.from(data['tags'] as Map? ?? {});
      final name = tags['name'] as String?;
      final center = data['center'] as Map<String, dynamic>?;
      final lat = (data['lat'] ?? center?['lat']) as num?;
      final lon = (data['lon'] ?? center?['lon']) as num?;

      if (name == null || lat == null || lon == null) {
        continue;
      }

      final id = 'osm-${data['type']}-${data['id']}';

      if (!seen.add(id)) {
        continue;
      }

      final street = [
        tags['addr:housenumber'],
        tags['addr:street'],
      ].whereType<String>().join(' ');

      activities.add(
        Activity(
          id: id,
          name: name,
          description: (tags['description'] as String?) ?? '',
          address: street,
          city: (tags['addr:city'] as String?) ?? '',
          latitude: lat.toDouble(),
          longitude: lon.toDouble(),
          categories: _categoriesFor(tags, name, criteria.categories),
          accessibility: _accessibilityFor(tags),
          website: (tags['website'] ?? tags['contact:website']) as String?,
          phone: (tags['phone'] ?? tags['contact:phone']) as String?,
          openingHours: tags['opening_hours'] as String?,
          wikipedia: tags['wikipedia'] as String?,
          imageUrl: _imageUrl(tags),
          distanceKm: SampleActivityRepository.distanceKm(
            criteria.latitude,
            criteria.longitude,
            lat.toDouble(),
            lon.toDouble(),
          ),
        ),
      );
    }

    activities.sort((a, b) => a.distanceKm!.compareTo(b.distanceKm!));
    return activities;
  }

  static String? _imageUrl(Map<String, dynamic> tags) {
    final image = tags['image'] as String?;

    if (image != null && image.startsWith('https://')) {
      return image;
    }

    final commons = tags['wikimedia_commons'] as String?;

    if (commons != null && commons.startsWith('File:')) {
      return 'https://commons.wikimedia.org/wiki/Special:FilePath/'
          '${Uri.encodeComponent(commons.substring(5))}?width=480';
    }

    return null;
  }

  static List<String> _categoriesFor(
    Map<String, dynamic> tags,
    String name,
    List<String> requested,
  ) {
    final categories = <String>[];

    for (final interest in requested) {
      final matchers = interestTags[interest];

      final matches = matchers == null
          ? name.toLowerCase().contains(interest.toLowerCase())
          : matchers.entries.any(
              (entry) => entry.value.contains(tags[entry.key]),
            );

      if (matches) {
        categories.add(interest);
      }
    }

    return categories;
  }

  static List<String> _accessibilityFor(Map<String, dynamic> tags) {
    final needs = <String>[];

    switch (tags['wheelchair']) {
      case 'yes' || 'designated':
        needs.addAll(['Fauteuil roulant', 'Mobilité réduite', 'Difficulté à marcher']);
      case 'limited':
        needs.addAll(['Mobilité réduite', 'Difficulté à marcher']);
    }

    if (tags['tactile_paving'] == 'yes') {
      needs.add('Déficience visuelle');
    }

    if (tags['hearing_loop'] == 'yes') {
      needs.add('Déficience auditive');
    }

    return needs;
  }
}
