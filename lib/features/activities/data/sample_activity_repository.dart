import 'dart:math' as math;

import '../domain/activity.dart';
import '../domain/search_criteria.dart';
import 'activity_repository.dart';

/// Données d'exemple utilisées tant que Supabase n'est pas configuré.
/// Même logique de filtrage que la fonction SQL `search_activities`.
class SampleActivityRepository implements ActivityRepository {
  @override
  Future<List<Activity>> search(SearchCriteria criteria) async {
    final results = <Activity>[];

    for (final activity in _activities) {
      final distance = distanceKm(
        criteria.latitude,
        criteria.longitude,
        activity.latitude,
        activity.longitude,
      );

      if (distance > criteria.radiusKm) {
        continue;
      }

      final matchesInterest = criteria.categories.isEmpty ||
          activity.categories.any(criteria.categories.contains);
      final matchesAccessibility =
          criteria.accessibility.every(activity.accessibility.contains);

      if (matchesInterest && matchesAccessibility) {
        results.add(activity.withDistance(distance));
      }
    }

    results.sort((a, b) => a.distanceKm!.compareTo(b.distanceKm!));
    return results;
  }

  static double distanceKm(double lat1, double lon1, double lat2, double lon2) {
    double rad(double deg) => deg * math.pi / 180;

    final dLat = rad(lat2 - lat1);
    final dLon = rad(lon2 - lon1);
    final a = math.pow(math.sin(dLat / 2), 2) +
        math.cos(rad(lat1)) *
            math.cos(rad(lat2)) *
            math.pow(math.sin(dLon / 2), 2);

    return 2 * 6371 * math.asin(math.sqrt(a));
  }

  static const _activities = <Activity>[
    Activity(
      id: 'sample-1',
      name: 'Palais des Beaux-Arts de Lille',
      description: 'L’un des plus grands musées de France, accessible de plain-pied.',
      address: 'Place de la République',
      city: 'Lille',
      latitude: 50.63146,
      longitude: 3.06093,
      categories: ['Musées', 'Culture', 'Patrimoine'],
      accessibility: ['Mobilité réduite', 'Fauteuil roulant', 'Difficulté à marcher'],
    ),
    Activity(
      id: 'sample-2',
      name: 'Citadelle de Lille et Bois de Boulogne',
      description: 'Promenade le long des remparts et des allées du parc.',
      address: 'Avenue du 43e Régiment d’Infanterie',
      city: 'Lille',
      latitude: 50.64074,
      longitude: 3.04590,
      categories: ['Nature', 'Histoire', 'Promenade', 'Patrimoine'],
      accessibility: ['Difficulté à marcher', 'Mobilité réduite'],
    ),
    Activity(
      id: 'sample-3',
      name: 'Zoo de Lille',
      description: 'Parc animalier gratuit au cœur de la ville, chemins larges.',
      address: '155 Avenue de la Marne',
      city: 'Lille',
      latitude: 50.64189,
      longitude: 3.04861,
      categories: ['Animaux', 'Nature', 'Loisirs', 'Promenade'],
      accessibility: ['Fauteuil roulant', 'Mobilité réduite', 'Difficulté à marcher'],
    ),
    Activity(
      id: 'sample-4',
      name: 'LaM - Lille Métropole Musée d’art moderne',
      description: 'Musée d’art moderne, d’art contemporain et d’art brut.',
      address: '1 Allée du Musée',
      city: 'Villeneuve-d’Ascq',
      latitude: 50.64983,
      longitude: 3.14570,
      categories: ['Musées', 'Culture'],
      accessibility: [
        'Fauteuil roulant',
        'Mobilité réduite',
        'Déficience visuelle',
        'Déficience auditive',
      ],
    ),
    Activity(
      id: 'sample-5',
      name: 'Parc du Héron',
      description: 'Grand parc naturel avec sentiers aménagés autour des étangs.',
      address: 'Chemin du Halage',
      city: 'Villeneuve-d’Ascq',
      latitude: 50.62790,
      longitude: 3.15950,
      categories: ['Nature', 'Promenade', 'Animaux'],
      accessibility: ['Mobilité réduite', 'Difficulté à marcher'],
    ),
    Activity(
      id: 'sample-6',
      name: 'Louvre-Lens',
      description: 'Musée sur un ancien carreau de mine, entièrement accessible.',
      address: '99 Rue Paul Bert',
      city: 'Lens',
      latitude: 50.43210,
      longitude: 2.81800,
      categories: ['Musées', 'Culture', 'Histoire'],
      accessibility: [
        'Fauteuil roulant',
        'Mobilité réduite',
        'Déficience visuelle',
        'Déficience auditive',
        'Troubles cognitifs',
      ],
    ),
    Activity(
      id: 'sample-7',
      name: 'Beffroi d’Arras et Boves',
      description: 'Beffroi classé à l’UNESCO et places baroques d’Arras.',
      address: 'Place des Héros',
      city: 'Arras',
      latitude: 50.29120,
      longitude: 2.77720,
      categories: ['Histoire', 'Patrimoine', 'Culture', 'Promenade'],
      accessibility: ['Mobilité réduite'],
    ),
    Activity(
      id: 'sample-8',
      name: 'Stade Pierre-Mauroy - visite',
      description: 'Visite guidée du stade et de ses coulisses.',
      address: '261 Boulevard de Tournai',
      city: 'Villeneuve-d’Ascq',
      latitude: 50.61190,
      longitude: 3.13040,
      categories: ['Sport', 'Loisirs'],
      accessibility: ['Fauteuil roulant', 'Mobilité réduite'],
    ),
    Activity(
      id: 'sample-9',
      name: 'Marché de Wazemmes',
      description: 'Grand marché populaire, gastronomie locale et ambiance.',
      address: 'Place de la Nouvelle Aventure',
      city: 'Lille',
      latitude: 50.62490,
      longitude: 3.05220,
      categories: ['Gastronomie', 'Promenade', 'Loisirs'],
      accessibility: ['Difficulté à marcher'],
    ),
    Activity(
      id: 'sample-10',
      name: 'Opéra de Lille',
      description: 'Opéra, danse et concerts, boucle magnétique en salle.',
      address: 'Place du Théâtre',
      city: 'Lille',
      latitude: 50.63770,
      longitude: 3.06330,
      categories: ['Spectacles', 'Culture', 'Patrimoine'],
      accessibility: ['Fauteuil roulant', 'Mobilité réduite', 'Déficience auditive'],
    ),
  ];
}
