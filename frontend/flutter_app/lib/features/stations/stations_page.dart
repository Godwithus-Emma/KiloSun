import 'package:flutter/material.dart';

import '../../core/config/app_config.dart';
import '../../core/network/api_client.dart';
import '../../repositories/locations_repository.dart';

class StationsPage extends StatefulWidget {
  const StationsPage({super.key});

  @override
  State<StationsPage> createState() => _StationsPageState();
}

class _StationsPageState extends State<StationsPage> {
  late final ApiClient _api = ApiClient(baseUrl: AppConfig.apiBaseUrl);
  late final LocationsRepository _locations = LocationsRepository(_api);
  late final Future<List<Map<String, dynamic>>> _locationsFuture =
      _locations.list();
  Map<String, dynamic>? _location;
  Map<String, dynamic>? _result;
  Map<String, dynamic>? _model;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _api.close();
    super.dispose();
  }

  Future<void> _load(String id) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final encodedId = Uri.encodeQueryComponent(id);
      Future<Map<String, dynamic>> capture(String path) async {
        try {
          return {'data': await _api.getJson(path)};
        } catch (error) {
          return {'error': error.toString()};
        }
      }

      final responses = await Future.wait([
        capture('stations/nearby?location_id=$encodedId'),
        capture('weather?location_id=$encodedId'),
      ]);
      if (mounted) {
        setState(() {
          _result = responses[0]['data'] as Map<String, dynamic>?;
          _model = responses[1]['data'] as Map<String, dynamic>?;
          final errors = responses
              .map((response) => response['error'] as String?)
              .whereType<String>()
              .toList();
          _error = errors.isEmpty ? null : errors.join('\n');
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 28, 24, 30),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 980),
            child: FutureBuilder<List<Map<String, dynamic>>>(
              future: _locationsFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return Center(child: Text(snapshot.error.toString()));
                }
                final locations = snapshot.data ?? [];
                if (locations.isEmpty) {
                  return const Center(
                      child: Text(
                          'Add a location to search for nearby stations.'));
                }
                _location ??= locations.firstWhere(
                  (item) => item['is_primary'] == true,
                  orElse: () => locations.first,
                );
                return _content(locations);
              },
            ),
          ),
        ),
      );

  Widget _content(List<Map<String, dynamic>> locations) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Weather stations',
              style: Theme.of(context)
                  .textTheme
                  .headlineMedium
                  ?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 5),
          Text('Recent METAR/SPECI airport reports near a saved location.',
              style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant)),
          const SizedBox(height: 20),
          SizedBox(
            width: 260,
            child: DropdownButtonFormField<String>(
              value: _location!['id'] as String,
              decoration: const InputDecoration(
                  labelText: 'Location', border: OutlineInputBorder()),
              items: [
                for (final item in locations)
                  DropdownMenuItem(
                      value: item['id'] as String,
                      child: Text(item['name'] as String))
              ],
              onChanged: (id) {
                final item =
                    locations.firstWhere((location) => location['id'] == id);
                setState(() {
                  _location = item;
                  _result = null;
                  _model = null;
                });
                _load(id!);
              },
            ),
          ),
          const SizedBox(height: 12),
          Row(children: [
            FilledButton.icon(
              onPressed:
                  _loading ? null : () => _load(_location!['id'] as String),
              icon: const Icon(Icons.radar_rounded),
              label: const Text('Find nearby reports'),
            ),
            const SizedBox(width: 12),
            if (_loading)
              const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2)),
          ]),
          if (_error != null) ...[
            const SizedBox(height: 12),
            _notice(Icons.cloud_off_outlined, _error!),
          ],
          if (_result case final result?) ...[
            const SizedBox(height: 18),
            _results(result),
          ] else if (_model case final model?) ...[
            const SizedBox(height: 18),
            _modelOnly(model),
          ] else if (!_loading && _error == null) ...[
            const SizedBox(height: 18),
            _notice(Icons.info_outline_rounded,
                'Station readings are airport observations. They may not represent conditions at a home or street, even when the airport is nearby.'),
          ],
        ],
      );

  Widget _results(Map<String, dynamic> result) {
    final stations =
        (result['observations'] as List<dynamic>).cast<Map<String, dynamic>>();
    return Expanded(
      child: ListView(children: [
        _notice(
          result['status'] == 'available'
              ? Icons.sensors_rounded
              : Icons.event_busy_outlined,
          result['detail'] as String? ?? 'No station detail available.',
        ),
        const SizedBox(height: 10),
        if (stations.isNotEmpty && _model != null)
          _comparisonCard(stations.first, _model!),
        if (stations.isNotEmpty && _model != null) const SizedBox(height: 10),
        if (stations.isEmpty)
          _notice(Icons.info_outline_rounded,
              'No recent airport report was found in the search area.'),
        if (stations.isEmpty && _model != null) _modelSummary(_model!),
        for (final station in stations)
          _stationCard(
              station, station['station_id'] == result['selected_station_id']),
        const SizedBox(height: 8),
        Text(
            'Source: Aviation Weather Center · Airport observations are not direct measurements at your selected location.',
            style: TextStyle(
                fontSize: 11,
                color: Theme.of(context).colorScheme.onSurfaceVariant)),
      ]),
    );
  }

  Widget _modelOnly(Map<String, dynamic> model) {
    return Expanded(
      child: ListView(children: [
        _notice(Icons.cloud_outlined,
            'Airport observations are unavailable. Open-Meteo is still available; its values are model estimates.'),
        _modelSummary(model),
      ]),
    );
  }

  Widget _modelSummary(Map<String, dynamic> model) {
    final current = model['current'] as Map<String, dynamic>? ?? {};
    return Card(
      child: ListTile(
        title: const Text('Open-Meteo · current model estimate'),
        subtitle: Text(
            'Temperature ${_number(current['temperature_2m'])} °C · Wind ${_number(current['wind_speed_10m'])} km/h'),
      ),
    );
  }

  Widget _comparisonCard(
      Map<String, dynamic> station, Map<String, dynamic> model) {
    final colors = Theme.of(context).colorScheme;
    final current = model['current'] as Map<String, dynamic>? ?? {};
    final modelTemp = current['temperature_2m'] as num?;
    final stationTemp = station['temperature_c'] as num?;
    final modelWind = current['wind_speed_10m'] as num?;
    final stationWind = station['wind_speed_kt'] as num?;
    final stationWindKmh = stationWind == null ? null : stationWind * 1.852;
    return Card(
      color: colors.surfaceContainerHigh,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Provider comparison',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
          const SizedBox(height: 4),
          Text(
              'Open-Meteo model estimate vs ${station['station_id']} airport observation. These are different data types and may represent different times; this is context, not an accuracy score.',
              style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant)),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(
                child: _comparisonColumn(
                    'Open-Meteo · current model',
                    'Temperature',
                    modelTemp,
                    '°C',
                    'Wind',
                    modelWind,
                    ' km/h')),
            const SizedBox(width: 18),
            Expanded(
                child: _comparisonColumn(
                    'Aviation Weather Center · ${station['station_id']}',
                    'Temperature',
                    stationTemp,
                    '°C',
                    'Wind',
                    stationWindKmh,
                    ' km/h')),
          ]),
          if (modelTemp != null && stationTemp != null) ...[
            const SizedBox(height: 12),
            Text(
                'Temperature difference: ${_difference(stationTemp - modelTemp)} °C · station report ${_age(station['age_minutes'] as int?)} old, ${_number(station['distance_km'])} km away',
                style:
                    const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
          ],
        ]),
      ),
    );
  }

  Widget _comparisonColumn(
          String heading,
          String firstLabel,
          Object? first,
          String firstUnit,
          String secondLabel,
          Object? second,
          String secondUnit) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(heading,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
        const SizedBox(height: 7),
        Text('$firstLabel: ${_number(first)}$firstUnit'),
        Text('$secondLabel: ${_number(second)}$secondUnit'),
      ]);

  Widget _stationCard(Map<String, dynamic> station, bool selected) {
    final clouds =
        (station['cloud_layers'] as List<dynamic>).cast<Map<String, dynamic>>();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.flight_outlined, color: Color(0xFF146C75)),
            const SizedBox(width: 10),
            Expanded(
                child: Text(
                    '${station['station_id']} · ${station['station_name'] ?? 'Airport station'}',
                    style: const TextStyle(fontWeight: FontWeight.w700))),
            if (selected) const _SelectedPill(),
          ]),
          const SizedBox(height: 5),
          Text(
              '${station['station_type']} observation · ${_number(station['distance_km'])} km away · ${_age(station['age_minutes'] as int?)} old',
              style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.onSurfaceVariant)),
          const SizedBox(height: 14),
          Wrap(spacing: 22, runSpacing: 10, children: [
            _value('Temperature', station['temperature_c'], '°C'),
            _value('Dew point', station['dewpoint_c'], '°C'),
            _value('Wind', station['wind_speed_kt'], ' kt'),
            _value('Wind direction', station['wind_direction_degrees'], '°'),
            _value('Visibility', station['visibility_sm'], ' sm'),
            _value('Pressure', station['altimeter_hpa'], ' hPa'),
            _value('Elevation', station['elevation_m'], ' m'),
          ]),
          if (clouds.isNotEmpty) ...[
            const SizedBox(height: 11),
            Text(
                'Cloud layers: ${clouds.map((layer) => '${layer['cover'] ?? '—'} ${layer['base'] ?? '—'} ft').join(' · ')}',
                style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ],
          const SizedBox(height: 12),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            childrenPadding: EdgeInsets.zero,
            title: const Text('Raw METAR', style: TextStyle(fontSize: 13)),
            children: [
              SelectableText(
                  station['raw_metar'] as String? ?? 'No raw report provided.')
            ],
          ),
          const SizedBox(height: 5),
          Text((station['selection_reasons'] as List<dynamic>).join(' · '),
              style: TextStyle(
                  fontSize: 11,
                  color: Theme.of(context).colorScheme.onSurfaceVariant)),
        ]),
      ),
    );
  }

  Widget _value(String label, Object? value, String unit) => SizedBox(
      width: 135,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label,
            style: TextStyle(
                fontSize: 11,
                color: Theme.of(context).colorScheme.onSurfaceVariant)),
        Text('${value ?? '—'}$unit',
            style: const TextStyle(fontWeight: FontWeight.w600))
      ]));
  Widget _notice(IconData icon, String message) => Card(
      child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            Icon(icon, color: const Color(0xFF146C75)),
            const SizedBox(width: 12),
            Expanded(child: Text(message))
          ])));
  String _number(Object? value) =>
      value is num ? value.toStringAsFixed(1) : '—';
  String _difference(num value) =>
      '${value > 0 ? '+' : ''}${value.toStringAsFixed(1)}';
  String _age(int? minutes) => minutes == null
      ? '—'
      : minutes < 60
          ? '$minutes min'
          : '${(minutes / 60).toStringAsFixed(1)} hr';
}

class _SelectedPill extends StatelessWidget {
  const _SelectedPill();
  @override
  Widget build(BuildContext context) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.primaryContainer,
          borderRadius: BorderRadius.circular(12)),
      child: Text('Best match',
          style: TextStyle(
              fontSize: 10,
              color: Theme.of(context).colorScheme.onPrimaryContainer)));
}
