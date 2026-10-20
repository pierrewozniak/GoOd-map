import 'dart:async';

import 'package:flutter/material.dart';

import 'package:maplibre_gl/maplibre_gl.dart';

import '../../../core/services/geocoding_service.dart';
import '../../../core/services/location_service.dart';
import '../../activities/data/activity_repository.dart';
import '../../activities/domain/search_criteria.dart';
import '../../map/presentation/map_page.dart';

class SearchPage extends StatefulWidget {
  const SearchPage({super.key});

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  static const _accessibilityOptions = <String>[
    'Mobilité réduite',
    'Fauteuil roulant',
    'Difficulté à marcher',
    'Déficience visuelle',
    'Déficience auditive',
    'Troubles cognitifs',
  ];

  static const _interestOptions = <String>[
    'Nature',
    'Animaux',
    'Histoire',
    'Patrimoine',
    'Culture',
    'Musées',
    'Sport',
    'Gastronomie',
    'Spectacles',
    'Loisirs',
    'Promenade',
  ];

  static const _radiusOptions = <int>[5, 10, 20, 50];

  final _formKey = GlobalKey<FormState>();
  final _placeController = TextEditingController();
  final _customAccessibilityController = TextEditingController();
  final _customInterestsController = TextEditingController();
  final _locationService = LocationService();
  final _geocodingService = GeocodingService();
  final ActivityRepository _repository = ActivityRepository.create();

  final Set<String> _selectedAccessibility = {};
  final Set<String> _selectedInterests = {};

  double? _latitude;
  double? _longitude;
  int _radiusKm = 10;
  bool _isLocating = false;
  bool _isSearching = false;

  bool get _hasCurrentLocation => _latitude != null && _longitude != null;

  @override
  void dispose() {
    _placeController.dispose();
    _customAccessibilityController.dispose();
    _customInterestsController.dispose();
    super.dispose();
  }

  Future<void> _useCurrentLocation() async {
    if (_isLocating) {
      return;
    }

    setState(() {
      _isLocating = true;
    });

    try {
      final position = await _locationService.getCurrentPosition();

      if (!mounted) {
        return;
      }

      _placeController.clear();
      setState(() {
        _latitude = position.latitude;
        _longitude = position.longitude;
      });

      _showMessage('Votre position actuelle sera utilisée pour la recherche.');
    } on LocationServiceUnavailableException {
      _showMessage('La localisation est désactivée sur cet appareil.');
    } on LocationPermissionDeniedException {
      _showMessage('L’accès à votre position a été refusé.');
    } on LocationPermissionPermanentlyDeniedException {
      _showMessage('L’accès à votre position est bloqué dans les réglages.');
    } on TimeoutException {
      _showMessage('La localisation prend trop de temps. Réessayez.');
    } catch (_) {
      _showMessage('Impossible de récupérer votre position.');
    } finally {
      if (mounted) {
        setState(() {
          _isLocating = false;
        });
      }
    }
  }

  void _onPlaceChanged(String value) {
    if (value.trim().isEmpty || !_hasCurrentLocation) {
      return;
    }

    setState(() {
      _latitude = null;
      _longitude = null;
    });
  }

  List<String> get _interests => [
        ..._selectedInterests,
        ..._customInterestsController.text
            .split(',')
            .map((interest) => interest.trim())
            .where((interest) => interest.isNotEmpty),
      ];

  Future<void> _submit() async {
    if (_isSearching) {
      return;
    }

    final formIsValid = _formKey.currentState?.validate() ?? false;

    if (!formIsValid) {
      return;
    }

    if (_interests.isEmpty) {
      _showMessage('Indiquez au moins un centre d’intérêt.');
      return;
    }

    setState(() {
      _isSearching = true;
    });

    try {
      var latitude = _latitude;
      var longitude = _longitude;
      String? label;

      if (latitude == null || longitude == null) {
        final place = _placeController.text.trim();
        final geocoded = await _geocodingService.geocode(place);

        if (geocoded == null) {
          _showMessage('Lieu introuvable : « $place ». Essayez une autre ville.');
          return;
        }

        latitude = geocoded.latitude;
        longitude = geocoded.longitude;
        label = place;
      }

      final activities = await _repository.search(
        SearchCriteria(
          latitude: latitude,
          longitude: longitude,
          radiusKm: _radiusKm,
          categories: _interests,
          accessibility: _selectedAccessibility.toList(),
        ),
      );

      if (!mounted) {
        return;
      }

      if (activities.isEmpty) {
        _showMessage(
          'Aucune activité trouvée. Élargissez le rayon ou retirez un critère.',
        );
        return;
      }

      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => MapPage(
            activities: activities,
            searchCenter: LatLng(latitude!, longitude!),
            searchLabel: label,
          ),
        ),
      );
    } on GeocodingException {
      _showMessage('Le service de recherche de lieux est indisponible.');
    } on ActivitySearchException {
      _showMessage('La recherche a échoué. Vérifiez votre connexion.');
    } on TimeoutException {
      _showMessage('La recherche prend trop de temps. Réessayez.');
    } catch (_) {
      _showMessage('Une erreur est survenue pendant la recherche.');
    } finally {
      if (mounted) {
        setState(() {
          _isSearching = false;
        });
      }
    }
  }

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _openMap() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const MapPage()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Good Maps'),
        actions: [
          IconButton(
            onPressed: _openMap,
            tooltip: 'Voir la carte de test',
            icon: const Icon(Icons.map_outlined),
          ),
        ],
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Trouver une activité adaptée',
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Indiquez un lieu, vos besoins d’accessibilité et ce qui vous intéresse.',
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                    const SizedBox(height: 32),
                    _SectionTitle(
                      icon: Icons.location_on_outlined,
                      title: 'Où chercher ?',
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _placeController,
                      decoration: const InputDecoration(
                        labelText: 'Lieu',
                        hintText: 'Ex. Lille, Arras, Valenciennes…',
                        border: OutlineInputBorder(),
                      ),
                      textInputAction: TextInputAction.next,
                      onChanged: _onPlaceChanged,
                      validator: (value) {
                        if (_hasCurrentLocation) {
                          return null;
                        }

                        if (value == null || value.trim().isEmpty) {
                          return 'Saisissez un lieu ou utilisez votre position.';
                        }

                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: _isLocating ? null : _useCurrentLocation,
                      icon: _isLocating
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.my_location),
                      label: Text(
                        _hasCurrentLocation
                            ? 'Position actuelle sélectionnée'
                            : 'Utiliser ma position',
                      ),
                    ),
                    if (_hasCurrentLocation) ...[
                      const SizedBox(height: 8),
                      const Text(
                        'La position est utilisée uniquement pour cette recherche et n’est pas enregistrée.',
                      ),
                    ],
                    const SizedBox(height: 32),
                    _SectionTitle(
                      icon: Icons.accessible_forward_outlined,
                      title: 'Besoins d’accessibilité',
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Sélectionnez seulement les besoins qui vous sont utiles.',
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final option in _accessibilityOptions)
                          FilterChip(
                            label: Text(option),
                            selected: _selectedAccessibility.contains(option),
                            onSelected: (selected) {
                              setState(() {
                                if (selected) {
                                  _selectedAccessibility.add(option);
                                } else {
                                  _selectedAccessibility.remove(option);
                                }
                              });
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _customAccessibilityController,
                      decoration: const InputDecoration(
                        labelText: 'Autres besoins',
                        hintText: 'Vous pouvez préciser librement vos contraintes',
                        border: OutlineInputBorder(),
                      ),
                      maxLines: 2,
                    ),
                    const SizedBox(height: 32),
                    _SectionTitle(
                      icon: Icons.interests_outlined,
                      title: 'Centres d’intérêt',
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final option in _interestOptions)
                          FilterChip(
                            label: Text(option),
                            selected: _selectedInterests.contains(option),
                            onSelected: (selected) {
                              setState(() {
                                if (selected) {
                                  _selectedInterests.add(option);
                                } else {
                                  _selectedInterests.remove(option);
                                }
                              });
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _customInterestsController,
                      decoration: const InputDecoration(
                        labelText: 'Autres centres d’intérêt',
                        hintText: 'Séparés par des virgules, ex. photographie, trains',
                        border: OutlineInputBorder(),
                      ),
                      maxLines: 2,
                    ),
                    const SizedBox(height: 32),
                    _SectionTitle(
                      icon: Icons.radar_outlined,
                      title: 'Rayon de recherche',
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<int>(
                      initialValue: _radiusKm,
                      decoration: const InputDecoration(
                        labelText: 'Distance maximale',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        for (final radius in _radiusOptions)
                          DropdownMenuItem<int>(
                            value: radius,
                            child: Text('$radius km'),
                          ),
                      ],
                      onChanged: (value) {
                        if (value == null) {
                          return;
                        }

                        setState(() {
                          _radiusKm = value;
                        });
                      },
                    ),
                    const SizedBox(height: 32),
                    FilledButton.icon(
                      onPressed: _isSearching ? null : _submit,
                      icon: _isSearching
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.search),
                      label: const Padding(
                        padding: EdgeInsets.symmetric(vertical: 14),
                        child: Text('Rechercher des activités'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.icon, required this.title});

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
      ],
    );
  }
}
