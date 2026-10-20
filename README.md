# good_maps

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.

## Données d'activités (Supabase)

Sans configuration, l'application cherche des lieux réels dans OpenStreetMap (API Overpass, sans clé,
avec repli automatique sur un second serveur). Pour utiliser votre propre base d'activités avec Supabase :

1. Créer un projet sur https://supabase.com.
2. Exécuter [supabase/schema.sql](supabase/schema.sql) dans *SQL Editor* (table, sécurité RLS en lecture seule, fonction `search_activities`, données d'exemple).
3. Lancer l'application avec l'URL et la clé `anon` (*Project Settings > API*) :

```
flutter run -d chrome --dart-define=SUPABASE_URL=https://xxxx.supabase.co --dart-define=SUPABASE_ANON_KEY=eyJ...
```

La clé `anon` est publique par conception ; la sécurité repose sur les règles RLS du schéma.

## Recherche

- Le champ « Lieu » est converti en coordonnées via Nominatim (OpenStreetMap).
- Un résultat doit couvrir **tous** les besoins d'accessibilité cochés et **au moins un** centre d'intérêt.
- Avec OpenStreetMap, l'accessibilité est déduite des tags `wheelchair`, `tactile_paving` et `hearing_loop`. Seuls les besoins « Fauteuil roulant », « Mobilité réduite » et « Difficulté à marcher » filtrent réellement (via `wheelchair`) ; les autres besoins sont affichés dans la fiche quand l'information existe, mais ne filtrent pas, les données OSM étant trop rares.
- Les données d'exemple (`SampleActivityRepository`) ne servent plus qu'aux tests.

## Fenêtre au survol d'un lieu

Au survol d'un marqueur, une fenêtre affiche la photo, l'adresse, le téléphone et les horaires.

- **Sans clé** : données OpenStreetMap (adresse, téléphone, horaires en texte) et photo Wikipédia/Wikimedia quand le lieu en a une.
- **Avec Google Places** (adresse, téléphone, **ouvert/fermé** en direct, photo Google) : activer *Places API (New)* dans Google Cloud (facturation requise, quota gratuit mensuel), créer une clé restreinte à votre domaine, puis ajouter `--dart-define=GOOGLE_PLACES_API_KEY=...` au lancement.
