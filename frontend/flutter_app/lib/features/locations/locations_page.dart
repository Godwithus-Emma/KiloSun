import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../../core/config/app_config.dart';
import '../../core/network/api_client.dart';
import '../../repositories/locations_repository.dart';

class LocationsPage extends StatefulWidget {
  const LocationsPage({
    super.key,
    this.apiClient,
    this.openAddDialogOnStart = false,
    this.onInitialAddDialogStarted,
  });

  final ApiClient? apiClient;
  final bool openAddDialogOnStart;
  final VoidCallback? onInitialAddDialogStarted;

  @override
  State<LocationsPage> createState() => _LocationsPageState();
}

class _LocationsPageState extends State<LocationsPage> {
  late final bool _ownsApi = widget.apiClient == null;
  late final ApiClient _api =
      widget.apiClient ?? ApiClient(baseUrl: AppConfig.apiBaseUrl);
  late final LocationsRepository _repository = LocationsRepository(_api);
  late Future<List<Map<String, dynamic>>> _locations = _repository.list();

  @override
  void initState() {
    super.initState();
    if (widget.openAddDialogOnStart) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        widget.onInitialAddDialogStarted?.call();
        _addLocation();
      });
    }
  }

  @override
  void dispose() {
    if (_ownsApi) _api.close();
    super.dispose();
  }

  void _reload() => setState(() {
        _locations = _repository.list();
      });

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
                LayoutBuilder(builder: (context, _) {
                  final heading = Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Locations',
                          style: Theme.of(context)
                              .textTheme
                              .headlineMedium
                              ?.copyWith(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 5),
                      Text('Save the places you want to follow.',
                          style: TextStyle(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant)),
                    ],
                  );
                  final addButton = FilledButton.icon(
                    onPressed: _addLocation,
                    icon: const Icon(Icons.add_location_alt_outlined),
                    label: const Text('Add location'),
                  );
                  if (MediaQuery.sizeOf(context).width < 600) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        heading,
                        Align(
                            alignment: Alignment.centerRight, child: addButton),
                      ],
                    );
                  }
                  return Row(children: [
                    Expanded(child: heading),
                    addButton,
                  ]);
                }),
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
                  style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant),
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
          backgroundColor: Theme.of(context).colorScheme.primaryContainer,
          child: Icon(
            location['is_primary'] == true
                ? Icons.star_rounded
                : Icons.location_on_outlined,
            color: const Color(0xFF146C75),
          ),
        ),
        title: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 9,
          runSpacing: 4,
          children: [
            Text(location['name'] as String? ?? 'Saved location',
                style: const TextStyle(fontWeight: FontWeight.w700)),
            if (location['is_primary'] == true) ...[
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
          color: Theme.of(context).colorScheme.primaryContainer,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text('Primary',
            style: TextStyle(
                fontSize: 10,
                color: Theme.of(context).colorScheme.onPrimaryContainer)),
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
  Timer? _searchDebounce;
  int _searchRequest = 0;
  bool _searching = false;
  bool _locating = false;
  bool _saving = false;
  String? _error;
  String? _searchError;
  String? _locationError;
  String? _timezone;
  String? _country;
  String? _region;
  String? _city;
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
    _searchDebounce?.cancel();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchRequest++;
    if (value.trim().length < 3) {
      _searchRequest++;
      setState(() {
        _results = [];
        _searching = false;
        _searchError = null;
      });
      return;
    }
    final query = value.trim();
    _searchDebounce = Timer(
      const Duration(milliseconds: 450),
      () => _findPlaces(query),
    );
  }

  Future<void> _findPlaces([String? query]) async {
    _searchDebounce?.cancel();
    final searchTerm = (query ?? _search.text).trim();
    if (searchTerm.length < 2) return;
    final request = ++_searchRequest;
    setState(() {
      _searching = true;
      _searchError = null;
    });
    try {
      final results = await widget.repository.search(searchTerm);
      if (!mounted || request != _searchRequest) return;
      setState(() {
        _results = results;
        _searchError = results.isEmpty ? 'No matching places found.' : null;
      });
    } catch (error) {
      if (mounted && request == _searchRequest) {
        setState(() {
          _results = [];
          _searchError = error.toString();
        });
      }
    } finally {
      if (mounted && request == _searchRequest) {
        setState(() => _searching = false);
      }
    }
  }

  Future<void> _useCurrentLocation() async {
    setState(() {
      _locating = true;
      _locationError = null;
    });
    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 20),
        ),
      );
      if (!mounted) return;
      Map<String, dynamic>? address;
      try {
        address = await widget.repository.reverse(
          position.latitude,
          position.longitude,
        );
      } catch (_) {
        // Coordinates are still useful when the address service is offline.
      }
      if (!mounted) return;
      setState(() {
        _latitude.text = position.latitude.toStringAsFixed(6);
        _longitude.text = position.longitude.toStringAsFixed(6);
        _name.text = address?['name'] as String? ?? 'My current location';
        _timezone = null;
        _country = address?['country'] as String?;
        _region = address?['admin1'] as String?;
        _city = address?['city'] as String?;
        _elevation = null;
        _results = [];
        _error = null;
        _locationError = null;
      });
      _mapController.move(
        LatLng(position.latitude, position.longitude),
        15,
      );
    } on PermissionDeniedException {
      if (mounted) {
        setState(() => _locationError =
            'Allow location access in your browser or device settings, then try again.');
      }
    } on LocationServiceDisabledException {
      if (mounted) {
        setState(() =>
            _locationError = 'Turn on location services, then try again.');
      }
    } on TimeoutException {
      if (mounted) {
        setState(() => _locationError =
            'Could not get your location in time. Check your device location and try again.');
      }
    } catch (_) {
      if (mounted) {
        setState(() => _locationError =
            'Could not get your location. Allow location access and try again.');
      }
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  void _selectResult(Map<String, dynamic> result) {
    _searchDebounce?.cancel();
    _searchRequest++;
    setState(() {
      _name.text = result['name'] as String? ?? '';
      _latitude.text = (result['latitude'] as num).toString();
      _longitude.text = (result['longitude'] as num).toString();
      _timezone = result['timezone'] as String?;
      _country = result['country'] as String?;
      _region = result['admin1'] as String?;
      _city = result['city'] as String?;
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
        if (_city != null) 'city': _city,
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
      _country = null;
      _region = null;
      _city = null;
      _elevation = null;
    });
  }

  void _coordinateChanged() {
    setState(() {
      _timezone = null;
      _country = null;
      _region = null;
      _city = null;
      _elevation = null;
    });
  }

  @override
  Widget build(BuildContext context) => Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.9,
          ),
          child: SizedBox(
            width: 540,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
                  child: Text('Add a location',
                      style: Theme.of(context).textTheme.headlineSmall),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          OutlinedButton.icon(
                            onPressed: _locating ? null : _useCurrentLocation,
                            icon: _locating
                                ? const SizedBox.square(
                                    dimension: 18,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2),
                                  )
                                : const Icon(Icons.my_location_rounded),
                            label: Text(_locating
                                ? 'Finding your location…'
                                : 'Use my current location'),
                          ),
                          if (_locationError != null) ...[
                            const SizedBox(height: 6),
                            Text(
                              _locationError!,
                              style: TextStyle(
                                  color: Theme.of(context).colorScheme.error),
                            ),
                          ],
                          const SizedBox(height: 12),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  TextField(
                                    controller: _search,
                                    textInputAction: TextInputAction.search,
                                    onSubmitted: (_) => _findPlaces(),
                                    onChanged: _onSearchChanged,
                                    decoration: const InputDecoration(
                                      labelText: 'Search a place',
                                      hintText:
                                          'Street, landmark, or place name',
                                      prefixIcon: Icon(Icons.search_rounded),
                                      border: OutlineInputBorder(),
                                    ),
                                  ),
                                  Align(
                                    alignment: Alignment.centerRight,
                                    child: IconButton.filledTonal(
                                      onPressed:
                                          _searching ? null : _findPlaces,
                                      icon: _searching
                                          ? const SizedBox.square(
                                              dimension: 18,
                                              child: CircularProgressIndicator(
                                                  strokeWidth: 2),
                                            )
                                          : const Icon(Icons.search_rounded),
                                      tooltip: 'Search places',
                                    ),
                                  ),
                                ],
                              ),
                              const Padding(
                                padding: EdgeInsets.only(top: 5),
                                child: Text(
                                    'Address search by OpenStreetMap · Weather by Open-Meteo.',
                                    style: TextStyle(fontSize: 11)),
                              ),
                              if (_searchError != null) ...[
                                const SizedBox(height: 5),
                                Text(
                                  _searchError!,
                                  style: TextStyle(
                                      color:
                                          Theme.of(context).colorScheme.error),
                                ),
                              ],
                              if (_results.isNotEmpty)
                                Container(
                                  margin: const EdgeInsets.only(top: 7),
                                  constraints:
                                      const BoxConstraints(maxHeight: 180),
                                  decoration: BoxDecoration(
                                    border: Border.all(
                                        color: Theme.of(context).dividerColor),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: ListView.builder(
                                    shrinkWrap: true,
                                    itemCount: _results.length,
                                    itemBuilder: (context, index) {
                                      final result = _results[index];
                                      final detail = [
                                        result['street'],
                                        result['city'],
                                        result['admin1'],
                                        result['country'],
                                        result['postcode'],
                                      ]
                                          .whereType<String>()
                                          .where((part) => part.isNotEmpty)
                                          .join(', ');
                                      return ListTile(
                                        dense: true,
                                        leading:
                                            const Icon(Icons.place_outlined),
                                        title: Text(
                                          result['label'] as String? ??
                                              result['name'] as String,
                                        ),
                                        subtitle: detail.isEmpty
                                            ? null
                                            : Text(detail),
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
                              Column(children: [
                                TextField(
                                  controller: _latitude,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                          decimal: true, signed: true),
                                  decoration: const InputDecoration(
                                      labelText: 'Latitude',
                                      border: OutlineInputBorder()),
                                  onChanged: (_) => _coordinateChanged(),
                                ),
                                const SizedBox(height: 10),
                                TextField(
                                  controller: _longitude,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                          decimal: true, signed: true),
                                  decoration: const InputDecoration(
                                      labelText: 'Longitude',
                                      border: OutlineInputBorder()),
                                  onChanged: (_) => _coordinateChanged(),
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
                                              size: 40,
                                              color: Color(0xFF146C75)),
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
                                        color: Theme.of(context)
                                            .colorScheme
                                            .error)),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: Wrap(
                    alignment: WrapAlignment.end,
                    runSpacing: 8,
                    children: [
                      TextButton(
                          onPressed:
                              _saving ? null : () => Navigator.pop(context),
                          child: const Text('Cancel')),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: _saving ? null : _save,
                        child: _saving
                            ? const SizedBox.square(
                                dimension: 18,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2))
                            : const Text('Save location'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}
