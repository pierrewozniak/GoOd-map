import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/activity.dart';
import '../domain/search_criteria.dart';
import 'activity_repository.dart';

class SupabaseActivityRepository implements ActivityRepository {
  @override
  Future<List<Activity>> search(SearchCriteria criteria) async {
    try {
      final rows = await Supabase.instance.client.rpc<List<dynamic>>(
        'search_activities',
        params: {
          'p_latitude': criteria.latitude,
          'p_longitude': criteria.longitude,
          'p_radius_km': criteria.radiusKm,
          'p_categories': criteria.categories,
          'p_accessibility': criteria.accessibility,
        },
      );

      return rows
          .map((row) => Activity.fromJson(row as Map<String, dynamic>))
          .toList();
    } catch (_) {
      throw const ActivitySearchException();
    }
  }
}
