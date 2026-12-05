import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../core/config/app_config.dart';
import '../../core/network/api_client.dart';
import '../../repositories/locations_repository.dart';

class LocationsPage extends StatefulWidget {
  const LocationsPage({super.key});

  @override
  State<LocationsPage> createState() => _LocationsPageState();
}

class _LocationsPageState extends State<LocationsPage> {
  late final ApiClient _api = ApiClient(baseUrl: AppConfig.apiBaseUrl);
  late final LocationsRepository _repository = LocationsRepository(_api);
  late Future<List<Map<String, dynamic>>> _locations = _repository.list();

  @override
  void dispose() {
    _api.close();
    super.dispose();
  }

  void _reload() => setState(() => _locations = _repository.list());

  Future<void> _addLocation() async {
    final created = await showDialog<bool>(
      context: context,
      builder: (_) => _LocationDialog(repository: _repository),
    );
    if (created == true) _reload();
  }

  Future<void> _makePrimary(String id) async {
    try {
      await _api.patchJson('locations/$id', {'is_primary': true});
      _reload();
    } catch (error) {
      if (mounted) _message(error.toString());
    }
  }

  Future<void> _renameLocation(Map<String, dynamic> location) async {
    final controller =
        TextEditingController(text: location['name'] as String? ?? '');
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Rename location'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 160,
          decoration: const InputDecoration(labelText: 'Location name'),
          onSubmitted: (value) => Navigator.pop(context, value.trim()),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(context, controller.text.trim()),
              child: const Text('Save')),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.isEmpty) return;
    try {
      await _api.patchJson('locations/${location['id']}', {'name': name});
      _reload();
    } catch (error) {
      if (mounted) _message(error.toString());
    }
  }

  Future<void> _deleteLocation(String id) async {
    try {
      await _repository.delete(id);
      _reload();
    } catch (error) {
      if (mounted) _message(error.toString());
    }
  }

  void _message(String message) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(message)));

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 28, 24, 32),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 920),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Locations',
                              style: Theme.of(context)
                                  .textTheme
                                  .headlineMedium
                                  ?.copyWith(fontWeight: FontWeight.w700)),
                          const SizedBox(height: 5),
                          Text('Save the places you want to follow.',
                              style:
                                  TextStyle(color: Colors.blueGrey.shade600)),
                        ],
                      ),
                    ),
                    FilledButton.icon(
                      onPressed: _addLocation,
                      icon: const Icon(Icons.add_location_alt_outlined),
                      label: const Text('Add location'),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                Expanded(
                  child: FutureBuilder<List<Map<String, dynamic>>>(
                    future: _locations,
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      if (snapshot.hasError) {
                        return _emptyState(
                          icon: Icons.cloud_off_outlined,
                          title: 'Could not load your locations',
                          message: snapshot.error.toString(),
                          action: TextButton.icon(
                            onPressed: _reload,
                            icon: const Icon(Icons.refresh_rounded),
                            label: const Text('Try again'),
                          ),
                        );
                      }
                      final locations = snapshot.data ?? [];
                      if (locations.isEmpty) {
                        return _emptyState(
                          icon: Icons.add_location_alt_outlined,
                          title: 'Add your first location',
                          message:
                              'Search a place, enter coordinates, or pick a point on the map.',
                          action: FilledButton.icon(
                            onPressed: _addLocation,
                            icon: const Icon(Icons.add),
                            label: const Text('Add location'),
                          ),
                        );
                      }
                      return ListView.separated(
                        itemCount: locations.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (context, index) =>
                            _locationCard(locations[index]),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      );

  Widget _emptyState({
    required IconData icon,
    required String title,
    required String message,
    required Widget action,
  }) =>
      Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 42, color: const Color(0xFF60918C)),
              const SizedBox(height: 14),
              Text(title,
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w700),
                  textAlign: TextAlign.center),
              const SizedBox(height: 7),
              Text(message,
                  style: TextStyle(color: Colors.blueGrey.shade600),
                  textAlign: TextAlign.center),
              const SizedBox(height: 16),
              action,
            ],
          ),
        ),
      );

  Widget _locationCard(Map<String, dynamic> location) {
    final region = [location['city'], location['region'], location['country']]
        .whereType<String>()
        .where((part) => part.isNotEmpty)
        .toSet()
        .join(', ');
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
        leading: CircleAvatar(
          backgroundColor: const Color(0xFFE8F3F1),
          child: Icon(
            location['is_primary'] == true
                ? Icons.star_rounded
                : Icons.location_on_outlined,
            color: const Color(0xFF146C75),
          ),
        ),
        title: Row(
          children: [
            Flexible(
              child: Text(location['name'] as String? ?? 'Saved location',
                  style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
            if (location['is_primary'] == true) ...[
              const SizedBox(width: 9),
              const _PrimaryPill(),
            ],
          ],
        ),
        subtitle: Text(
          '${region.isEmpty ? 'Coordinates' : region} · ${(location['latitude'] as num).toStringAsFixed(4)}, ${(location['longitude'] as num).toStringAsFixed(4)} · ${location['timezone']}',
          maxLines: 2,
        ),
        trailing: PopupMenuButton<String>(
          onSelected: (action) {
            final id = location['id'] as String;
            if (action == 'primary') _makePrimary(id);
            if (action == 'rename') _renameLocation(location);
            if (action == 'delete') _deleteLocation(id);
          },
          itemBuilder: (_) => [
            const PopupMenuItem(value: 'rename', child: Text('Rename')),
            if (location['is_primary'] != true)
              const PopupMenuItem(
                  value: 'primary', child: Text('Set as primary')),
            const PopupMenuItem(
                value: 'delete', child: Text('Remove location')),
          ],
        ),
      ),
    );
  }
}

class _PrimaryPill extends StatelessWidget {
  const _PrimaryPill();
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: const Color(0xFFE8F3F1),
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Text('Primary',
            style: TextStyle(fontSize: 10, color: Color(0xFF146C75))),
      );
}

class _LocationDialog extends StatefulWidget {
  const _LocationDialog({required this.repository});
  final LocationsRepository repository;

  @override
  State<_LocationDialog> createState() => _LocationDialogState();
}

class _LocationDialogState extends State<_LocationDialog> {
  final MapController _mapController = MapController();
  final _name = TextEditingController();
  final _latitude = TextEditingController(text: '6.5244');
  final _longitude = TextEditingController(text: '3.3792');
  final _search = TextEditingController();
  List<Map<String, dynamic>> _results = [];
  bool _searching = false;
  bool _saving = false;
  String? _error;
  String? _timezone;
  String? _country;
  String? _region;
  double? _elevation;

  LatLng get _point => LatLng(
        double.tryParse(_latitude.text) ?? 6.5244,
        double.tryParse(_longitude.text) ?? 3.3792,
      );

  @override
  void dispose() {
    _name.dispose();
    _latitude.dispose();
    _longitude.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<void> _findPlaces() async {
    if (_search.text.trim().length < 2) return;
    setState(() {
      _searching = true;
      _error = null;
    });
    try {
      _results = await widget.repository.search(_search.text.trim());
      if (_results.isEmpty) _error = 'No matching places found.';
    } catch (error) {
      _error = error.toString();
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  void _selectResult(Map<String, dynamic> result) {
    setState(() {
      _name.text = result['name'] as String? ?? '';
      _latitude.text = (result['latitude'] as num).toString();
      _longitude.text = (result['longitude'] as num).toString();
      _timezone = result['timezone'] as String?;
      _country = result['country'] as String?;
      _region = result['admin1'] as String?;
      _elevation = (result['elevation'] as num?)?.toDouble();
      _results = [];
    });
    _mapController.move(
      LatLng((result['latitude'] as num).toDouble(),
          (result['longitude'] as num).toDouble()),
      10,
    );
  }

  Future<void> _save() async {
    final lat = double.tryParse(_latitude.text.trim());
    final lng = double.tryParse(_longitude.text.trim());
    if (_name.text.trim().isEmpty) {
      setState(() => _error = 'Enter a name for this location.');
      return;
    }
    if (lat == null ||
        lat < -90 ||
        lat > 90 ||
        lng == null ||
        lng < -180 ||
        lng > 180) {
      setState(() => _error = 'Enter valid latitude and longitude values.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.repository.create({
        'name': _name.text.trim(),
        'latitude': lat,
        'longitude': lng,
        if (_timezone != null) 'timezone': _timezone,
        if (_country != null) 'country': _country,
        if (_region != null) 'region': _region,
        if (_elevation != null) 'elevation': _elevation,
      });
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _mapTap(TapPosition tapPosition, LatLng point) {
    setState(() {
      _latitude.text = point.latitude.toStringAsFixed(5);
      _longitude.text = point.longitude.toStringAsFixed(5);
      _timezone = null;
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Add a location'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(children: [
                  Expanded(
                    child: TextField(
                      controller: _search,
                      textInputAction: TextInputAction.search,
                      onSubmitted: (_) => _findPlaces(),
                      decoration: const InputDecoration(
                        labelText: 'Search a place',
                        hintText: 'e.g. Lagos, Nigeria',
                        prefixIcon: Icon(Icons.search_rounded),
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    onPressed: _searching ? null : _findPlaces,
                    icon: _searching
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.search_rounded),
                    tooltip: 'Search places',
                  ),
                ]),
                const Padding(
                  padding: EdgeInsets.only(top: 5),
                  child: Text('Place search data: GeoNames via Open-Meteo.',
                      style: TextStyle(fontSize: 11)),
                ),
                if (_results.isNotEmpty)
                  Container(
                    margin: const EdgeInsets.only(top: 7),
                    constraints: const BoxConstraints(maxHeight: 180),
                    decoration: BoxDecoration(
                      border: Border.all(color: Theme.of(context).dividerColor),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: _results.length,
                      itemBuilder: (context, index) {
                        final result = _results[index];
                        final detail = [result['admin1'], result['country']]
                            .whereType<String>()
                            .where((part) => part.isNotEmpty)
                            .join(', ');
                        return ListTile(
                          dense: true,
                          leading: const Icon(Icons.place_outlined),
                          title: Text(result['name'] as String),
                          subtitle: detail.isEmpty ? null : Text(detail),
                          onTap: () => _selectResult(result),
                        );
                      },
                    ),
                  ),
                const SizedBox(height: 14),
                TextField(
                  controller: _name,
                  decoration: const InputDecoration(
                    labelText: 'Location name',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(
                    child: TextField(
                      controller: _latitude,
                      keyboardType: const TextInputType.numberWithOptions(
                          decimal: true, signed: true),
                      decoration: const InputDecoration(
                          labelText: 'Latitude', border: OutlineInputBorder()),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _longitude,
                      keyboardType: const TextInputType.numberWithOptions(
                          decimal: true, signed: true),
                      decoration: const InputDecoration(
                          labelText: 'Longitude', border: OutlineInputBorder()),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                ]),
                const SizedBox(height: 12),
                SizedBox(
                  height: 220,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: FlutterMap(
                      mapController: _mapController,
                      options: MapOptions(
                        initialCenter: _point,
                        initialZoom: 10,
                        onTap: _mapTap,
                      ),
                      children: [
                        TileLayer(
                          urlTemplate:
                              'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                          userAgentPackageName:
                              'com.kilosun.weatherintelligence',
                        ),
                        MarkerLayer(markers: [
                          Marker(
                            point: _point,
                            width: 40,
                            height: 44,
                            child: const Icon(Icons.location_pin,
                                size: 40, color: Color(0xFF146C75)),
                          ),
                        ]),
                      ],
                    ),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.only(top: 5),
                  child: Text(
                      '© OpenStreetMap contributors · Tap the map to place the marker',
                      style: TextStyle(fontSize: 11)),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 10),
                  Text(_error!,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.error)),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
              onPressed: _saving ? null : () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Save location'),
          ),
        ],
      );
}
