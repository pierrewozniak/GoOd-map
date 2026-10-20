abstract final class GooglePlacesConfig {
  static const apiKey = String.fromEnvironment('GOOGLE_PLACES_API_KEY');

  static bool get isConfigured => apiKey.isNotEmpty;
}
