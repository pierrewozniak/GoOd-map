import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:good_maps/core/config/map_config.dart';
import 'package:good_maps/core/services/geocoding_service.dart';
import 'package:good_maps/features/activities/data/overpass_activity_repository.dart';
import 'package:good_maps/features/activities/data/sample_activity_repository.dart';
import 'package:good_maps/features/activities/domain/search_criteria.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  final repository = SampleActivityRepository();

  SearchCriteria lille({
    int radiusKm = 10,
    List<String> categories = const [],
    List<String> accessibility = const [],
  }) {
    return SearchCriteria(
      latitude: MapConfig.lilleLatitude,
      longitude: MapConfig.lilleLongitude,
      radiusKm: radiusKm,
      categories: categories,
      accessibility: accessibility,
    );
  }

  test('retourne les activités du rayon triées par distance', () async {
    final results = await repository.search(lille());

    expect(results, isNotEmpty);
    expect(results.every((a) => a.distanceKm! <= 10), isTrue);

    final distances = results.map((a) => a.distanceKm!).toList();
    expect([...distances]..sort(), distances);
  });

  test('exclut les activités hors du rayon', () async {
    final results = await repository.search(lille(radiusKm: 5));

    expect(results.any((a) => a.city == 'Lens'), isFalse);
  });

  test('filtre sur au moins un centre d’intérêt', () async {
    final results = await repository.search(lille(categories: ['Animaux']));

    expect(results, isNotEmpty);
    expect(results.every((a) => a.categories.contains('Animaux')), isTrue);
  });

  test('exige tous les besoins d’accessibilité demandés', () async {
    final results = await repository.search(
      lille(
        radiusKm: 50,
        accessibility: ['Fauteuil roulant', 'Déficience visuelle'],
      ),
    );

    expect(results, isNotEmpty);
    expect(
      results.every(
        (a) =>
            a.accessibility.contains('Fauteuil roulant') &&
            a.accessibility.contains('Déficience visuelle'),
      ),
      isTrue,
    );
  });

  test('le géocodage convertit un lieu en coordonnées', () async {
    final service = GeocodingService(
      client: MockClient((request) async {
        expect(request.url.queryParameters['q'], 'Arras');

        return http.Response(
          jsonEncode([
            {'lat': '50.2910', 'lon': '2.7775', 'display_name': 'Arras, France'},
          ]),
          200,
        );
      }),
    );

    final result = await service.geocode('Arras');

    expect(result!.latitude, closeTo(50.291, 0.001));
    expect(result.longitude, closeTo(2.7775, 0.001));
  });

  test('le géocodage retourne null si le lieu est introuvable', () async {
    final service = GeocodingService(
      client: MockClient((_) async => http.Response('[]', 200)),
    );

    expect(await service.geocode('xxxxxx'), isNull);
  });

  group('Overpass', () {
    test('la requête applique le filtre fauteuil roulant et le rayon', () {
      final query = OverpassActivityRepository.buildQuery(
        lille(categories: ['Musées'], accessibility: ['Fauteuil roulant']),
      );

      expect(query, contains('around:10000,'));
      expect(query, contains('"tourism"~"^(museum)\$"'));
      expect(query, contains('["wheelchair"~"^(yes|designated)\$"]'));
    });

    test('un centre d’intérêt libre cherche dans le nom', () {
      final query = OverpassActivityRepository.buildQuery(
        lille(categories: ['trains']),
      );

      expect(query, contains('["name"~"trains",i]'));
    });

    test('analyse les éléments et déduit accessibilité et catégories', () async {
      final repo = OverpassActivityRepository(
        client: MockClient((request) async {
          expect(request.bodyFields['data'], contains('[out:json]'));

          return http.Response.bytes(
            utf8.encode(jsonEncode({
              'elements': [
                {
                  'type': 'way',
                  'id': 1,
                  'center': {'lat': 50.6315, 'lon': 3.0609},
                  'tags': {
                    'name': 'Musée test',
                    'tourism': 'museum',
                    'wheelchair': 'yes',
                    'addr:street': 'Rue Test',
                    'addr:housenumber': '4',
                  },
                },
                {
                  'type': 'node',
                  'id': 2,
                  'lat': 50.63,
                  'lon': 3.06,
                  'tags': {'tourism': 'museum'},
                },
              ],
            })),
            200,
          );
        }),
      );

      final results = await repo.search(
        lille(categories: ['Musées'], accessibility: ['Fauteuil roulant']),
      );

      expect(results, hasLength(1));
      expect(results.first.name, 'Musée test');
      expect(results.first.address, '4 Rue Test');
      expect(results.first.categories, ['Musées']);
      expect(results.first.accessibility, contains('Fauteuil roulant'));
      expect(results.first.distanceKm, isNotNull);
    });
  });
}
