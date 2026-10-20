import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import '../../../core/config/map_config.dart';
import '../../../core/services/location_service.dart';
import '../../activities/data/place_details_service.dart';
import '../../activities/domain/activity.dart';

class MapPage extends StatefulWidget {
  const MapPage({
    super.key,
    this.activities = const [],
    this.searchCenter,
    this.searchLabel,
  });

  final List<Activity> activities;
  final LatLng? searchCenter;
  final String? searchLabel;

  @override
  State<MapPage> createState() => _MapPageState();
}

class _MapPageState extends State<MapPage> {
  static const _hoverRadiusPx = 18.0;
  static const _hoverCardWidth = 280.0;
  static const _hoverCardEstimatedHeight = 300.0;

  final LocationService _locationService = LocationService();
  final PlaceDetailsService _detailsService = PlaceDetailsService.create();
  final Map<String, Activity> _activityByCircleId = {};
  final Map<String, Future<PlaceDetails?>> _detailsCache = {};

  MapLibreMapController? _mapController;
  Circle? _userCircle;

  Activity? _hoveredActivity;
  Offset _hoverAnchor = Offset.zero;
  bool _isProjecting = false;

  bool _styleLoaded = false;
  bool _isLocating = false;
  bool _hasUserLocation = false;

  bool get _hasResults => widget.activities.isNotEmpty;

  void _onMapCreated(MapLibreMapController controller) {
    _mapController = controller;
    controller.onCircleTapped.add(_onCircleTapped);
    controller.onMapMouseMove.add(_onMouseMove);
  }

  Future<void> _onStyleLoaded() async {
    _styleLoaded = true;
    await _showActivities();
  }

  /// Repère le lieu le plus proche du curseur (dans un rayon de quelques
  /// pixels) pour afficher sa fenêtre d'informations.
  Future<void> _onMouseMove(math.Point<double> cursor, LatLng _) async {
    final controller = _mapController;

    if (controller == null || !_hasResults || _isProjecting) {
      return;
    }

    _isProjecting = true;

    try {
      final points = await controller.toScreenLocationBatch([
        for (final activity in widget.activities)
          LatLng(activity.latitude, activity.longitude),
      ]);

      Activity? nearest;
      var nearestPoint = Offset.zero;
      var nearestDistance = _hoverRadiusPx;

      for (var i = 0; i < points.length; i++) {
        final x = points[i].x.toDouble();
        final y = points[i].y.toDouble();
        final distance = math.sqrt(
          math.pow(x - cursor.x, 2) + math.pow(y - cursor.y, 2),
        );

        if (distance < nearestDistance) {
          nearestDistance = distance;
          nearest = widget.activities[i];
          nearestPoint = Offset(x, y);
        }
      }

      if (!mounted || nearest?.id == _hoveredActivity?.id) {
        return;
      }

      setState(() {
        _hoveredActivity = nearest;
        _hoverAnchor = nearestPoint;
      });
    } finally {
      _isProjecting = false;
    }
  }

  Future<PlaceDetails?> _detailsFor(Activity activity) {
    return _detailsCache.putIfAbsent(
      activity.id,
      () => _detailsService
          .fetch(activity)
          .then<PlaceDetails?>((details) => details, onError: (_) => null),
    );
  }

  Future<void> _showActivities() async {
    final controller = _mapController;

    if (controller == null || !_hasResults) {
      return;
    }

    final circles = await controller.addCircles([
      for (final activity in widget.activities)
        CircleOptions(
          geometry: LatLng(activity.latitude, activity.longitude),
          circleRadius: 10,
          circleColor: '#2E7D32',
          circleStrokeWidth: 3,
          circleStrokeColor: '#FFFFFF',
        ),
    ]);

    for (var i = 0; i < circles.length; i++) {
      _activityByCircleId[circles[i].id] = widget.activities[i];
    }

    await _fitResults();
  }

  Future<void> _fitResults() async {
    final controller = _mapController;

    if (controller == null) {
      return;
    }

    final points = <LatLng>[
      for (final activity in widget.activities)
        LatLng(activity.latitude, activity.longitude),
      if (widget.searchCenter != null) widget.searchCenter!,
    ];

    if (points.length == 1) {
      await controller.animateCamera(
        CameraUpdate.newLatLngZoom(points.first, 14),
      );
      return;
    }

    final south = points.map((p) => p.latitude).reduce((a, b) => a < b ? a : b);
    final north = points.map((p) => p.latitude).reduce((a, b) => a > b ? a : b);
    final west = points.map((p) => p.longitude).reduce((a, b) => a < b ? a : b);
    final east = points.map((p) => p.longitude).reduce((a, b) => a > b ? a : b);

    await controller.animateCamera(
      CameraUpdate.newLatLngBounds(
        LatLngBounds(
          southwest: LatLng(south, west),
          northeast: LatLng(north, east),
        ),
        left: 48,
        right: 48,
        top: 48,
        bottom: 96,
      ),
    );
  }

  void _onCircleTapped(Circle circle) {
    final activity = _activityByCircleId[circle.id];

    if (activity != null) {
      _showActivityDetails(activity);
    }
  }

  void _showActivityDetails(Activity activity) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => _ActivityDetails(activity: activity),
    );
  }

  void _showResultsList() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        maxChildSize: 0.9,
        builder: (context, scrollController) => ListView.builder(
          controller: scrollController,
          itemCount: widget.activities.length,
          itemBuilder: (context, index) {
            final activity = widget.activities[index];

            return ListTile(
              title: Text(activity.name),
              subtitle: Text(_subtitle(activity)),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Navigator.of(context).pop();
                _mapController?.animateCamera(
                  CameraUpdate.newLatLngZoom(
                    LatLng(activity.latitude, activity.longitude),
                    15,
                  ),
                );
                _showActivityDetails(activity);
              },
            );
          },
        ),
      ),
    );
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

      final userLocation = LatLng(position.latitude, position.longitude);

      final controller = _mapController;

      if (controller == null || !_styleLoaded) {
        _showMessage('La carte n’est pas encore prête.');
        return;
      }

      final previous = _userCircle;
      if (previous != null) {
        await controller.removeCircle(previous);
      }

      _userCircle = await controller.addCircle(
        CircleOptions(
          geometry: userLocation,
          circleRadius: 8,
          circleColor: '#1565C0',
          circleStrokeWidth: 3,
          circleStrokeColor: '#FFFFFF',
        ),
      );

      await controller.animateCamera(
        CameraUpdate.newLatLngZoom(userLocation, 15),
        duration: const Duration(milliseconds: 900),
      );

      if (!mounted) {
        return;
      }

      setState(() {
        _hasUserLocation = true;
      });

      _showMessage('Position actuelle détectée.');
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

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }

    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Widget _buildHoverCard(Activity activity) {
    return Positioned.fill(
      child: IgnorePointer(
        child: LayoutBuilder(
          builder: (context, box) {
            var left = _hoverAnchor.dx + 16;

            if (left + _hoverCardWidth > box.maxWidth - 8) {
              left = _hoverAnchor.dx - _hoverCardWidth - 16;
            }

            final maxLeft = math.max(8.0, box.maxWidth - _hoverCardWidth - 8);
            final maxTop =
                math.max(8.0, box.maxHeight - _hoverCardEstimatedHeight - 8);

            return Stack(
              children: [
                Positioned(
                  left: left.clamp(8.0, maxLeft),
                  top: (_hoverAnchor.dy - 40).clamp(8.0, maxTop),
                  width: _hoverCardWidth,
                  child: _HoverCard(
                    activity: activity,
                    details: _detailsFor(activity),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final center = widget.searchCenter ??
        const LatLng(MapConfig.lilleLatitude, MapConfig.lilleLongitude);
    final hovered = _hoveredActivity;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _hasResults
              ? '${widget.activities.length} activité(s)'
              : 'Good Maps',
        ),
        actions: [
          if (_hasResults)
            IconButton(
              onPressed: _showResultsList,
              tooltip: 'Voir la liste des résultats',
              icon: const Icon(Icons.list),
            ),
        ],
      ),
      body: Stack(
        children: [
          Semantics(
            label: 'Carte des activités',
            child: MapLibreMap(
              styleString: MapConfig.styleUrl,
              initialCameraPosition: CameraPosition(
                target: center,
                zoom: MapConfig.initialZoom,
              ),
              onMapCreated: _onMapCreated,
              onStyleLoadedCallback: _onStyleLoaded,
            ),
          ),
          if (hovered != null) _buildHoverCard(hovered),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _isLocating ? null : _useCurrentLocation,
        icon: _isLocating
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.my_location),
        label: Text(
          _hasUserLocation
              ? 'Recentrer sur ma position'
              : 'Utiliser ma position',
        ),
      ),
    );
  }
}

String _subtitle(Activity activity) {
  final parts = <String>[
    if (activity.city.isNotEmpty) activity.city,
    if (activity.distanceKm != null)
      '${activity.distanceKm!.toStringAsFixed(1)} km',
  ];

  return parts.join(' · ');
}

/// Fenêtre affichée au survol d'un lieu : photo, adresse, téléphone, horaires.
class _HoverCard extends StatelessWidget {
  const _HoverCard({required this.activity, required this.details});

  final Activity activity;
  final Future<PlaceDetails?> details;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Material(
      elevation: 6,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: FutureBuilder<PlaceDetails?>(
        future: details,
        builder: (context, snapshot) {
          final loading = snapshot.connectionState != ConnectionState.done;
          final data = snapshot.data;
          final photoUrl = data?.photoUrl;

          final detailedAddress = data?.address;
          final address = detailedAddress != null && detailedAddress.isNotEmpty
              ? detailedAddress
              : [activity.address, activity.city]
                  .where((part) => part.isNotEmpty)
                  .join(', ');
          final phone = data?.phone ?? activity.phone;

          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (photoUrl != null)
                Image.network(
                  photoUrl,
                  height: 150,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) =>
                      const SizedBox.shrink(),
                  loadingBuilder: (context, child, progress) => progress == null
                      ? child
                      : const SizedBox(
                          height: 150,
                          child: Center(child: CircularProgressIndicator()),
                        ),
                ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(activity.name, style: textTheme.titleMedium),
                    const SizedBox(height: 8),
                    _InfoRow(
                      icon: Icons.place_outlined,
                      text: address.isNotEmpty
                          ? address
                          : 'Adresse non renseignée',
                    ),
                    _InfoRow(
                      icon: Icons.phone_outlined,
                      text: phone ?? 'Téléphone non renseigné',
                    ),
                    if (loading)
                      const _InfoRow(
                        icon: Icons.schedule,
                        text: 'Chargement des horaires…',
                      )
                    else
                      _OpeningRow(
                        openNow: data?.openNow,
                        hours: data?.openingHours ?? activity.openingHours,
                      ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.icon, required this.text, this.color});

  final IconData icon;
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: color == null
                  ? null
                  : TextStyle(color: color, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class _OpeningRow extends StatelessWidget {
  const _OpeningRow({required this.openNow, required this.hours});

  final bool? openNow;
  final String? hours;

  @override
  Widget build(BuildContext context) {
    if (openNow == true) {
      return _InfoRow(
        icon: Icons.schedule,
        text: 'Ouvert maintenant',
        color: Colors.green.shade700,
      );
    }

    if (openNow == false) {
      return _InfoRow(
        icon: Icons.schedule,
        text: 'Fermé actuellement',
        color: Colors.red.shade700,
      );
    }

    return _InfoRow(
      icon: Icons.schedule,
      text: hours != null ? 'Horaires : $hours' : 'Horaires non renseignés',
    );
  }
}

class _ActivityDetails extends StatelessWidget {
  const _ActivityDetails({required this.activity});

  final Activity activity;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(activity.name, style: textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(
              [
                if (activity.address.isNotEmpty) activity.address,
                if (activity.city.isNotEmpty) activity.city,
              ].join(', '),
              style: textTheme.bodyMedium,
            ),
            if (activity.distanceKm != null) ...[
              const SizedBox(height: 4),
              Text('À ${activity.distanceKm!.toStringAsFixed(1)} km'),
            ],
            if (activity.description.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(activity.description),
            ],
            if (activity.categories.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text('Centres d’intérêt', style: textTheme.titleSmall),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final category in activity.categories)
                    Chip(label: Text(category)),
                ],
              ),
            ],
            if (activity.accessibility.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text('Accessibilité', style: textTheme.titleSmall),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final need in activity.accessibility)
                    Chip(
                      avatar: const Icon(Icons.check, size: 18),
                      label: Text(need),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
