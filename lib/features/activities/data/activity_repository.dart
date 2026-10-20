import '../domain/activity.dart';
import '../domain/search_criteria.dart';
import 'overpass_activity_repository.dart';
import 'supabase_activity_repository.dart';
import '../../../core/config/supabase_config.dart';

abstract class ActivityRepository {
  Future<List<Activity>> search(SearchCriteria criteria);

  /// Supabase si les clés sont fournies, sinon OpenStreetMap (Overpass).
  factory ActivityRepository.create() {
    if (SupabaseConfig.isConfigured) {
      return SupabaseActivityRepository();
    }
    return OverpassActivityRepository();
  }
}

class ActivitySearchException implements Exception {
  const ActivitySearchException();
}
