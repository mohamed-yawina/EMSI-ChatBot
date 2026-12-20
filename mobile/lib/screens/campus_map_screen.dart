import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/campus_location.dart';
import '../theme/app_theme.dart';

class CampusMapScreen extends StatefulWidget {
  const CampusMapScreen({super.key});

  @override
  State<CampusMapScreen> createState() => _CampusMapScreenState();
}

class _CampusMapScreenState extends State<CampusMapScreen> {
  // Approximate map viewport for Morocco, never a campus location.
  static const _moroccoCenter = LatLng(31.8, -6.8);
  final _map = MapController();
  LatLng? _position;
  bool _busy = false;
  String? _error;
  String? _city;
  String _query = '';

  void _zoom(double delta) {
    final camera = _map.camera;
    _map.move(camera.center, (camera.zoom + delta).clamp(2.0, 19.0).toDouble());
  }

  void _details(CampusLocation campus) {
    final distance = _position == null ? null : campus.distanceKm(_position!);
    showModalBottomSheet<void>(context: context, showDragHandle: true, builder: (context) => SafeArea(child: SingleChildScrollView(padding: const EdgeInsets.all(AppTheme.space), child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(campus.name, style: Theme.of(context).textTheme.titleLarge),
      Text('${campus.address}, ${campus.city}, Maroc'),
      const Text('Adresse documentée — Brochure EMSI, p. 39'),
      Text(campus.verifiedPosition == null ? 'Coordonnées non vérifiées — confirmez la destination dans Google Maps.' : 'Coordonnées vérifiées'),
      if (distance != null) Text('${distance.toStringAsFixed(1)} km à vol d’oiseau'),
      if (campus.verifiedPosition != null) OutlinedButton.icon(onPressed: () { Navigator.of(context).pop(); _map.move(campus.verifiedPosition!, 15); }, icon: const Icon(Icons.location_on), label: const Text('Voir sur la carte')),
      FilledButton.icon(onPressed: () => _open(campus.directions), icon: const Icon(Icons.directions), label: const Text('Itinéraire Google Maps')),
    ]))));
  }

  Future<void> _locate() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (!kIsWeb && defaultTargetPlatform != TargetPlatform.android) {
        throw UnsupportedError(
          'Localisation indisponible sur cette plateforme.',
        );
      }
      if (!kIsWeb) {
        if (!await Geolocator.isLocationServiceEnabled()) {
          throw StateError('Activez la localisation dans les paramètres.');
        }
        var permission = await Geolocator.checkPermission();
        if (permission == LocationPermission.denied) {
          permission = await Geolocator.requestPermission();
        }
        if (permission == LocationPermission.deniedForever) {
          throw StateError(
            'Autorisez la localisation dans les paramètres de l’application.',
          );
        }
        if (permission == LocationPermission.denied) {
          throw StateError('Permission de localisation refusée.');
        }
      }
      // On Web, the browser may prompt directly during getCurrentPosition.
      final result = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 20),
        ),
      );
      if (!mounted) return;
      final point = LatLng(result.latitude, result.longitude);
      setState(() => _position = point);
      _map.move(point, 13);
    } on TimeoutException {
      _showError('Délai dépassé. Réessayez la localisation.');
    } on PermissionDeniedException {
      _showError('Permission de localisation refusée.');
    } on StateError catch (error) {
      _showError(error.message.toString());
    } on UnsupportedError {
      _showError(
        'Localisation indisponible. Sur le Web, utilisez HTTPS ou localhost.',
      );
    } catch (_) {
      _showError('Position indisponible. Vérifiez les permissions et le GPS.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showError(String message) {
    if (mounted) setState(() => _error = message);
  }

  Future<void> _open(Uri uri) async {
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    } catch (_) {
      // The external application can be unavailable.
    }
    _showError('Impossible d’ouvrir le lien externe.');
  }

  @override
  void dispose() {
    _map.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final position = _position;
    final campuses = filterCampuses(emsiCampuses, city: _city, query: _query, origin: position);
    final cities = emsiCampuses.map((campus) => campus.city).toSet().toList()..sort();
    final nearest = position == null
        ? null
        : nearestCampus(position, campuses);
    return Scaffold(
      appBar: AppBar(title: const Text('Carte des campus')),
      body: SafeArea(
        child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: AppTheme.contentWidth), child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextField(key: const ValueKey('campus-search'), onChanged: (value) => setState(() => _query = value), decoration: const InputDecoration(labelText: 'Rechercher un campus', prefixIcon: Icon(Icons.search))),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 4, children: [
              ChoiceChip(label: const Text('Toutes les villes'), selected: _city == null, onSelected: (_) => setState(() => _city = null)),
              for (final city in cities) ChoiceChip(label: Text(city), selected: _city == city, onSelected: (selected) => setState(() => _city = selected ? city : null)),
            ]),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: _busy ? null : _locate,
              icon: _busy
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.my_location),
              label: Text(_busy ? 'Localisation…' : 'Ma position'),
            ),
            const Text(
              'La position reste dans cet écran. Les tuiles de carte sont chargées depuis OpenStreetMap.',
            ),
            if (_error != null)
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            const SizedBox(height: 12),
            ClipRRect(borderRadius: BorderRadius.circular(AppTheme.radius), child: SizedBox(
              height: 320,
              child: Stack(
                children: [
                  FlutterMap(
                    mapController: _map,
                    options: const MapOptions(
                      initialCenter: _moroccoCenter,
                      initialZoom: 5,
                      minZoom: 2,
                      maxZoom: 19,
                    ),
                    children: [
                      TileLayer(
                        urlTemplate:
                            'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName: 'com.example.emsi_chatbot',
                      ),
                      MarkerLayer(
                        markers: [
                          if (position != null)
                            Marker(
                              point: position,
                              child: const Icon(
                                Icons.my_location,
                                color: Colors.blue,
                                size: 32,
                              ),
                            ),
                          for (final campus in campuses)
                            if (campus.verifiedPosition != null)
                              Marker(
                                point: campus.verifiedPosition!,
                                width: 48, height: 48,
                                child: IconButton(
                                  tooltip: campus.name,
                                  onPressed: () => _details(campus),
                                  icon: const Icon(Icons.location_on, color: Colors.red, size: 36),
                                ),
                              ),
                        ],
                      ),
                    ],
                  ),
                  Positioned(top: 8, right: 8, child: Material(borderRadius: BorderRadius.circular(12), child: Column(mainAxisSize: MainAxisSize.min, children: [
                    IconButton(tooltip: 'Zoom avant', onPressed: () => _zoom(1), icon: const Icon(Icons.add)),
                    IconButton(tooltip: 'Zoom arrière', onPressed: () => _zoom(-1), icon: const Icon(Icons.remove)),
                    IconButton(tooltip: 'Recentrer sur ma position', onPressed: position == null ? null : () => _map.move(position, 13), icon: const Icon(Icons.my_location)),
                    IconButton(tooltip: 'Vue du Maroc', onPressed: () => _map.move(_moroccoCenter, 5), icon: const Icon(Icons.public)),
                  ]))),
                  Positioned(
                    bottom: 0,
                    right: 0,
                    child: Material(
                      child: InkWell(
                        onTap: () => _open(
                          Uri.parse('https://www.openstreetmap.org/copyright'),
                        ),
                        child: const Padding(
                          padding: EdgeInsets.all(4),
                          child: Text('© OpenStreetMap contributors'),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            )),
            const SizedBox(height: 12),
            if (nearest != null)
              Text('Campus vérifié le plus proche des résultats : ${nearest.name}'),
            if (nearest == null)
              const Text(
                'Distance et campus le plus proche indisponibles sans position et coordonnées vérifiées.',
              ),
            const Text('Adresses documentées — Brochure EMSI, p. 39'),
            Text('${campuses.length} campus · ${position == null ? 'Ordre alphabétique' : 'Distance vérifiée puis ordre alphabétique'}'),
            if (campuses.isEmpty) const Text('Aucun campus ne correspond à la recherche.'),
            for (final campus in campuses)
              Padding(padding: const EdgeInsets.only(top: 8), child: Card(child: ListTile(
                title: Text(campus.name),
                onTap: () => _details(campus),
                subtitle: Text(
                  '${campus.address}\n${campus.verifiedPosition == null
                      ? 'Coordonnées non vérifiées — itinéraire par adresse, destination à confirmer dans Google Maps'
                      : position == null
                      ? 'Coordonnées vérifiées — distance indisponible'
                      : 'Coordonnées vérifiées — ${campus.distanceKm(position)!.toStringAsFixed(1)} km à vol d’oiseau'}',
                ),
                trailing: IconButton(
                  tooltip: campus.verifiedPosition == null
                      ? 'Google Maps : itinéraire par adresse'
                      : 'Google Maps : itinéraire par coordonnées vérifiées',
                  icon: const Icon(Icons.directions),
                  onPressed: () => _open(campus.directions),
                ),
              ))),
          ],
        ))),
      ),
    );
  }
}
