import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:good_maps/features/activities/data/place_details_service.dart';
import 'package:good_maps/features/activities/domain/activity.dart';
import 'package:good_maps/features/activities/domain/opening_hours.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  // Mardi 20 octobre 2026.
  DateTime tuesday(int hour, [int minute = 0]) =>
      DateTime(2026, 10, 20, hour, minute);

  group('OpeningHours', () {
    const hours = 'Mo 14:00-18:00; We-Su 10:00-18:00';

    test('jour non listé = fermé', () {
      expect(OpeningHours.isOpenNow(hours, tuesday(15)), isFalse);
    });

    test('ouvert pendant une plage', () {
      expect(OpeningHours.isOpenNow(hours, DateTime(2026, 10, 21, 11)), isTrue);
    });

    test('fermé hors plage', () {
      expect(OpeningHours.isOpenNow(hours, DateTime(2026, 10, 21, 18)), isFalse);
    });

    test('plusieurs plages et jours en liste', () {
      const value = 'Mo,Tu 09:00-12:00,14:00-18:00';

      expect(OpeningHours.isOpenNow(value, tuesday(10)), isTrue);
      expect(OpeningHours.isOpenNow(value, tuesday(13)), isFalse);
      expect(OpeningHours.isOpenNow(value, tuesday(15)), isTrue);
    });

    test('plage qui passe minuit', () {
      const value = 'Tu 20:00-02:00';

      expect(OpeningHours.isOpenNow(value, tuesday(23)), isTrue);
      expect(OpeningHours.isOpenNow(value, DateTime(2026, 10, 21, 1)), isTrue);
      expect(OpeningHours.isOpenNow(value, DateTime(2026, 10, 21, 3)), isFalse);
    });

    test('une règle plus loin remplace la précédente (off)', () {
      const value = 'Mo-Su 09:00-18:00; Tu off';

      expect(OpeningHours.isOpenNow(value, tuesday(10)), isFalse);
      expect(OpeningHours.isOpenNow(value, DateTime(2026, 10, 21, 10)), isTrue);
    });

    test('24/7 et horaires illisibles', () {
      expect(OpeningHours.isOpenNow('24/7', tuesday(3)), isTrue);
      expect(OpeningHours.isOpenNow('sunrise-sunset', tuesday(12)), isNull);
      expect(OpeningHours.isOpenNow('Mo-Fr 09:00-18:00; PH off', tuesday(12)), isNull);
      expect(OpeningHours.isOpenNow(null, tuesday(12)), isNull);
    });
  });

  group('OsmPlaceDetailsService', () {
    const museum = Activity(
      id: 'osm-way-1',
      name: 'Musée d’histoire naturelle de Lille',
      latitude: 50.642,
      longitude: 3.044,
      openingHours: 'Mo-Su 09:00-18:00',
    );

    http.Response json(Object body) => http.Response.bytes(
          utf8.encode(jsonEncode(body)),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );

    test('complète adresse (géocodage inverse), photo (Wikipédia) et horaires',
        () async {
      final service = OsmPlaceDetailsService(
        clock: () => tuesday(11),
        client: MockClient((request) async {
          if (request.url.host == 'nominatim.openstreetmap.org') {
            return json({
              'address': {
                'house_number': '19',
                'road': 'Rue de Bruxelles',
                'postcode': '59000',
                'city': 'Lille',
              },
            });
          }

          expect(request.url.host, 'fr.wikipedia.org');

          return json({
            'query': {
              'pages': {
                '1': {
                  'title': 'Liste de musées d’histoire naturelle',
                  'index': 2,
                },
                '2': {
                  'title': 'Musée d’Histoire naturelle de Lille',
                  'index': 1,
                  'thumbnail': {'source': 'https://example.org/photo.jpg'},
                },
              },
            },
          });
        }),
      );

      final details = await service.fetch(museum);

      expect(details.address, '19 Rue de Bruxelles, 59000 Lille');
      expect(details.photoUrl, 'https://example.org/photo.jpg');
      expect(details.openNow, isTrue);
    });

    test('ignore une page Wikipédia au titre différent', () async {
      final service = OsmPlaceDetailsService(
        client: MockClient((request) async {
          if (request.url.host == 'nominatim.openstreetmap.org') {
            return json({'address': {}});
          }

          return json({
            'query': {
              'pages': {
                '1': {
                  'title': 'Tour Eiffel',
                  'index': 1,
                  'thumbnail': {'source': 'https://example.org/eiffel.jpg'},
                },
              },
            },
          });
        }),
      );

      expect((await service.fetch(museum)).photoUrl, isNull);
    });
  });
}
