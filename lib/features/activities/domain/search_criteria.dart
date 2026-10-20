class SearchCriteria {
  const SearchCriteria({
    required this.latitude,
    required this.longitude,
    required this.radiusKm,
    this.categories = const [],
    this.accessibility = const [],
  });

  final double latitude;
  final double longitude;
  final int radiusKm;

  /// Centres d'intérêt : une activité doit en couvrir au moins un.
  final List<String> categories;

  /// Besoins d'accessibilité : une activité doit tous les couvrir.
  final List<String> accessibility;
}
