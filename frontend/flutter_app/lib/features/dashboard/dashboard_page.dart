import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/config/app_config.dart';
import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../../repositories/locations_repository.dart';
import '../../repositories/weather_repository.dart';
import '../history/history_page.dart';
import '../locations/locations_page.dart';
import '../stations/stations_page.dart';

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key, this.apiClient});

  final ApiClient? apiClient;

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  late final ApiClient _api =
      widget.apiClient ?? ApiClient(baseUrl: AppConfig.apiBaseUrl);
  late final LocationsRepository _locations = LocationsRepository(_api);
  late final WeatherRepository _weatherRepository = WeatherRepository(_api);
  Future<Map<String, dynamic>>? _health;
  Future<Map<String, dynamic>?>? _weather;
  int _selectedNav = 0;
  bool _openAddLocationOnArrival = false;

  static const _navigation = [
    (Icons.grid_view_rounded, 'Dashboard'),
    (Icons.cloud_rounded, 'Forecast'),
    (Icons.history_rounded, 'History'),
    (Icons.compare_arrows_rounded, 'Compare'),
    (Icons.location_on_rounded, 'Locations'),
    (Icons.tune_rounded, 'Settings'),
  ];

  @override
  void initState() {
    super.initState();
    _reloadDashboard();
  }

  void _reloadDashboard() {
    _health = _api.getJson('health');
    _weather = _loadWeather();
  }

  Future<Map<String, dynamic>?> _loadWeather() async {
    final saved = await _locations.list();
    if (saved.isEmpty) return null;
    final location = saved.firstWhere(
      (item) => item['is_primary'] == true,
      orElse: () => saved.first,
    );
    return _weatherRepository.forLocation(location['id'] as String);
  }

  void _refresh() => setState(_reloadDashboard);

  void _selectNav(int index) => setState(() {
        _selectedNav = index;
        if (index == 0) _reloadDashboard();
      });

  void _addLocation() => setState(() {
        _selectedNav = 4;
        _openAddLocationOnArrival = true;
      });

  @override
  void dispose() {
    _api.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    return Scaffold(
      body: SafeArea(
        child: Row(children: [
          if (wide) _sidebar(),
          Expanded(
            child: _selectedNav == 4
                ? LocationsPage(
                    apiClient: _api,
                    openAddDialogOnStart: _openAddLocationOnArrival,
                    onInitialAddDialogStarted: () {
                      if (mounted) {
                        setState(() => _openAddLocationOnArrival = false);
                      }
                    },
                  )
                : _selectedNav == 3
                    ? const StationsPage()
                    : _selectedNav == 2
                        ? const HistoryPage()
                        : CustomScrollView(slivers: [
                            SliverToBoxAdapter(child: _header(wide)),
                            SliverPadding(
                              padding: EdgeInsets.fromLTRB(
                                  wide ? 36 : 20, 20, wide ? 36 : 20, 32),
                              sliver: SliverList.list(children: [
                                _intro(),
                                const SizedBox(height: 22),
                                _connectionCard(),
                                const SizedBox(height: 18),
                                _weatherPanel(),
                              ]),
                            ),
                          ]),
          ),
        ]),
      ),
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: switch (_selectedNav) {
                4 => 1,
                2 => 2,
                3 => 3,
                _ => 0
              },
              onDestinationSelected: (index) =>
                  _selectNav(switch (index) { 1 => 4, 2 => 2, 3 => 3, _ => 0 }),
              destinations: const [
                NavigationDestination(
                    icon: Icon(Icons.grid_view_rounded), label: 'Home'),
                NavigationDestination(
                    icon: Icon(Icons.location_on_rounded), label: 'Locations'),
                NavigationDestination(
                    icon: Icon(Icons.history_rounded), label: 'History'),
                NavigationDestination(
                    icon: Icon(Icons.radar_rounded), label: 'Stations'),
              ],
            ),
    );
  }

  Widget _sidebar() => Container(
        width: 236,
        padding: const EdgeInsets.fromLTRB(20, 26, 14, 20),
        decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(right: BorderSide(color: Color(0xFFE8EEEE)))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                    color: const Color(0xFFE5F3F1),
                    borderRadius: BorderRadius.circular(12)),
                child: const Icon(Icons.wb_cloudy_rounded,
                    color: Color(0xFF146C75))),
            const SizedBox(width: 11),
            const Expanded(
                child: Text('Weather\nIntelligence',
                    style:
                        TextStyle(fontWeight: FontWeight.w700, height: 1.2))),
          ]),
          const SizedBox(height: 42),
          for (var i = 0; i < _navigation.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: ListTile(
                selected: _selectedNav == i,
                selectedTileColor: const Color(0xFFE8F3F1),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
                leading: Icon(_navigation[i].$1, size: 20),
                title: Text(_navigation[i].$2,
                    style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w600)),
                onTap: () => _selectNav(i),
              ),
            ),
          const Spacer(),
          Text('A clear view of your weather',
              style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
        ]),
      );

  Widget _header(bool wide) => Padding(
        padding: EdgeInsets.fromLTRB(wide ? 36 : 20, 22, wide ? 36 : 20, 12),
        child: Row(children: [
          if (!wide)
            const Icon(Icons.wb_cloudy_rounded, color: Color(0xFF146C75)),
          if (!wide) const SizedBox(width: 10),
          if (wide) const Spacer(),
          if (wide)
            const Icon(Icons.location_on_outlined,
                size: 18, color: Color(0xFF557075)),
          if (wide) const SizedBox(width: 5),
          if (wide)
            FutureBuilder<Map<String, dynamic>?>(
              future: _weather,
              builder: (context, snapshot) => Text(
                snapshot.data?['location']?['name'] as String? ??
                    (snapshot.connectionState == ConnectionState.waiting
                        ? 'Loading location…'
                        : 'Choose a location'),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          if (wide) const SizedBox(width: 12),
          if (!wide) const Spacer(),
          IconButton(
              onPressed: _refresh,
              tooltip: 'Refresh weather',
              icon: const Icon(Icons.refresh_rounded)),
          if (wide) const SizedBox(width: 4),
          if (wide)
            const CircleAvatar(
                radius: 17,
                backgroundColor: Color(0xFFE3EFED),
                child: Icon(Icons.person_outline_rounded,
                    size: 19, color: Color(0xFF146C75))),
        ]),
      );

  Widget _intro() =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(DateFormat('EEEE, d MMMM').format(DateTime.now()),
            style: TextStyle(
                color: Colors.blueGrey.shade600, fontWeight: FontWeight.w500)),
        const SizedBox(height: 5),
        Text('Good day',
            style: Theme.of(context)
                .textTheme
                .headlineMedium
                ?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.8)),
        const SizedBox(height: 4),
        Text('Your local weather at a glance.',
            style: TextStyle(color: Colors.blueGrey.shade600)),
      ]);

  Widget _connectionCard() => Card(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(children: [
            Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                    color: const Color(0xFFEAF4F2),
                    borderRadius: BorderRadius.circular(13)),
                child:
                    const Icon(Icons.hub_outlined, color: Color(0xFF146C75))),
            const SizedBox(width: 14),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  const Text('Backend connection',
                      style: TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  FutureBuilder<Map<String, dynamic>>(
                    future: _health,
                    builder: (context, snapshot) {
                      final message = switch (snapshot.connectionState) {
                        ConnectionState.waiting =>
                          'Connecting to your weather service…',
                        _ when snapshot.hasError =>
                          snapshot.error is ApiException
                              ? (snapshot.error! as ApiException).message
                              : 'Could not connect to the backend.',
                        _ when snapshot.hasData =>
                          'API is online · database ${snapshot.data!['database'] ?? 'status unknown'}',
                        _ => 'Waiting for connection',
                      };
                      return Text(message,
                          style: TextStyle(
                              color: Colors.blueGrey.shade600, fontSize: 13));
                    },
                  ),
                ])),
            const SizedBox(width: 8),
            const Icon(Icons.circle, size: 10, color: Color(0xFF6C9B93)),
          ]),
        ),
      );

  Widget _weatherPanel() => FutureBuilder<Map<String, dynamic>?>(
        future: _weather,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Card(
              child: Padding(
                  padding: EdgeInsets.all(38),
                  child: Center(child: CircularProgressIndicator())),
            );
          }
          if (snapshot.hasError) {
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(22),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Weather is temporarily unavailable',
                          style: TextStyle(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 6),
                      Text(snapshot.error.toString(),
                          style: TextStyle(color: Colors.blueGrey.shade600)),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton.icon(
                            onPressed: _refresh,
                            icon: const Icon(Icons.refresh_rounded),
                            label: const Text('Refresh')),
                      ),
                    ]),
              ),
            );
          }
          final data = snapshot.data;
          if (data == null) return _noLocationCard();
          return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _currentWeatherCard(data),
                const SizedBox(height: 18),
                _forecast(data),
                const SizedBox(height: 12),
                const Text(
                  'Weather data by Open-Meteo (open-meteo.com) · CC BY 4.0 (creativecommons.org/licenses/by/4.0/). Current conditions are model estimates, not station observations.',
                  style: TextStyle(fontSize: 11, color: Color(0xFF63797A)),
                ),
              ]);
        },
      );

  Widget _noLocationCard() => Card(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: LayoutBuilder(builder: (context, _) {
            final message = const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Add a location to get started',
                    style: TextStyle(fontWeight: FontWeight.w700)),
                SizedBox(height: 4),
                Text('Search a place or choose coordinates on the map.'),
              ],
            );
            final icon = const Icon(Icons.add_location_alt_outlined,
                color: Color(0xFF146C75), size: 30);
            final action = TextButton(
                onPressed: _addLocation, child: const Text('Add location'));
            if (MediaQuery.sizeOf(context).width < 600) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(children: [
                    icon,
                    const SizedBox(width: 14),
                    Expanded(child: message),
                  ]),
                  Align(alignment: Alignment.centerRight, child: action),
                ],
              );
            }
            return Row(children: [
              icon,
              const SizedBox(width: 14),
              Expanded(child: message),
              action,
            ]);
          }),
        ),
      );

  Widget _currentWeatherCard(Map<String, dynamic> data) {
    final current = data['current'] as Map<String, dynamic>;
    final provenance = data['provenance'] as Map<String, dynamic>;
    final hourly =
        (data['hourly'] as List<dynamic>).cast<Map<String, dynamic>>();
    final daily = (data['daily'] as List<dynamic>).cast<Map<String, dynamic>>();
    final code = (current['weather_code'] as num?)?.toInt() ?? 0;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(_weatherIcon(code), color: const Color(0xFFE3A846)),
            const SizedBox(width: 10),
            const Text('Current estimate',
                style: TextStyle(fontWeight: FontWeight.w700)),
            const Spacer(),
            _tag('${provenance['provider']} · Modelled'),
          ]),
          const SizedBox(height: 28),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(_value(current['temperature_2m'], '°'),
                style: Theme.of(context)
                    .textTheme
                    .displayLarge
                    ?.copyWith(fontWeight: FontWeight.w600, height: 1)),
            const SizedBox(width: 14),
            Padding(
              padding: const EdgeInsets.only(bottom: 7),
              child: Text(
                  '${_description(code)}\nUpdated ${_shortTime(provenance['retrieved_local'] as String?)}',
                  style: const TextStyle(height: 1.45)),
            ),
          ]),
          const SizedBox(height: 22),
          const Divider(),
          const SizedBox(height: 12),
          Wrap(spacing: 24, runSpacing: 12, children: [
            _Metric(
                icon: Icons.thermostat_outlined,
                label: 'Feels like',
                value: _value(current['apparent_temperature'], '°')),
            _Metric(
                icon: Icons.water_drop_outlined,
                label: 'Humidity',
                value: _value(current['relative_humidity_2m'], '%')),
            _Metric(
                icon: Icons.air_rounded,
                label: 'Wind',
                value:
                    '${_value(current['wind_speed_10m'], ' km/h')} ${_windDirection(current['wind_direction_10m'])}'),
            _Metric(
                icon: Icons.umbrella_outlined,
                label: 'Rain chance',
                value: _value(
                    hourly.isNotEmpty
                        ? hourly.first['precipitation_probability']
                        : null,
                    '%')),
            _Metric(
                icon: Icons.water_drop_outlined,
                label: 'Expected rain',
                value: _value(
                    hourly.isNotEmpty ? hourly.first['precipitation'] : null,
                    ' mm')),
            _Metric(
                icon: Icons.cloud_outlined,
                label: 'Cloud cover',
                value: _value(current['cloud_cover'], '%')),
            _Metric(
                icon: Icons.speed_rounded,
                label: 'Pressure',
                value: _value(current['pressure_msl'], ' hPa')),
            _Metric(
                icon: Icons.wb_sunny_outlined,
                label: 'UV index',
                value: _value(current['uv_index'], '')),
          ]),
          if (daily.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(
              'Sunrise ${_shortTime(daily.first['sunrise'] as String?)}  ·  Sunset ${_shortTime(daily.first['sunset'] as String?)}',
              style: TextStyle(color: Colors.blueGrey.shade600, fontSize: 12),
            ),
          ],
        ]),
      ),
    );
  }

  Widget _forecast(Map<String, dynamic> data) {
    final hourly =
        (data['hourly'] as List<dynamic>).cast<Map<String, dynamic>>();
    final daily = (data['daily'] as List<dynamic>).cast<Map<String, dynamic>>();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (hourly.isNotEmpty) ...[
        const Text('Next hours', style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        SizedBox(
          height: 130,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: hourly.length.clamp(0, 12),
            separatorBuilder: (_, __) => const SizedBox(width: 9),
            itemBuilder: (context, index) {
              final hour = hourly[index];
              return SizedBox(
                width: 82,
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(9),
                    child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(_shortTime(hour['time'] as String?),
                              style: const TextStyle(fontSize: 12)),
                          const SizedBox(height: 7),
                          Icon(
                              _weatherIcon(
                                  (hour['weather_code'] as num?)?.toInt() ?? 0),
                              size: 20,
                              color: const Color(0xFFDEAA4E)),
                          const SizedBox(height: 6),
                          Text(_value(hour['temperature_2m'], '°'),
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700)),
                          Text(
                              '${_value(hour['precipitation_probability'], '%')} rain',
                              style: const TextStyle(fontSize: 10)),
                        ]),
                  ),
                ),
              );
            },
          ),
        ),
      ],
      const SizedBox(height: 16),
      const Text('7-day forecast',
          style: TextStyle(fontWeight: FontWeight.w700)),
      const SizedBox(height: 8),
      Card(
        child: Column(children: [
          for (var i = 0; i < daily.length; i++) ...[
            if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16),
            _dailyRow(daily[i], i == 0),
          ],
        ]),
      ),
    ]);
  }

  Widget _dailyRow(Map<String, dynamic> day, bool today) {
    final date = DateTime.tryParse(day['time'] as String? ?? '');
    final label = today
        ? 'Today'
        : date == null
            ? '—'
            : DateFormat('EEE').format(date);
    final code = (day['weather_code'] as num?)?.toInt() ?? 0;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
      child: Row(children: [
        SizedBox(
            width: 55,
            child: Text(label,
                style: const TextStyle(fontWeight: FontWeight.w600))),
        Icon(_weatherIcon(code), color: const Color(0xFFDEAA4E), size: 21),
        const SizedBox(width: 10),
        Expanded(
            child: Text(_description(code),
                style:
                    TextStyle(color: Colors.blueGrey.shade600, fontSize: 13))),
        Text(
            '${_value(day['temperature_2m_min'], '°')} / ${_value(day['temperature_2m_max'], '°')}',
            style: const TextStyle(fontWeight: FontWeight.w600)),
      ]),
    );
  }

  String _value(Object? value, String unit) =>
      value is num ? '${value.round()}$unit' : '—';

  String _shortTime(String? value) {
    if (value == null) return '—';
    final marker = value.indexOf('T');
    if (marker >= 0 && value.length >= marker + 6) {
      return value.substring(marker + 1, marker + 6);
    }
    final parsed = DateTime.tryParse(value);
    return parsed == null ? value : DateFormat('HH:mm').format(parsed);
  }

  String _windDirection(Object? degrees) {
    if (degrees is! num) return '';
    const directions = ['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'];
    return directions[(degrees / 45).round() % 8];
  }

  IconData _weatherIcon(int code) {
    if (code == 0) return Icons.wb_sunny_rounded;
    if (code <= 3) return Icons.cloud_queue_rounded;
    if (code >= 95) return Icons.thunderstorm_rounded;
    if (code >= 51) return Icons.umbrella_rounded;
    return Icons.cloud_rounded;
  }

  String _description(int code) {
    if (code == 0) return 'Clear sky';
    if (code == 1) return 'Mainly clear';
    if (code == 2) return 'Partly cloudy';
    if (code == 3) return 'Overcast';
    if ([45, 48].contains(code)) return 'Fog';
    if (code >= 51 && code <= 67) return 'Drizzle or rain';
    if (code >= 71 && code <= 77) return 'Snowfall';
    if (code >= 80 && code <= 82) return 'Rain showers';
    if (code >= 85 && code <= 86) return 'Snow showers';
    if (code >= 95) return 'Thunderstorm';
    return 'Weather code $code';
  }

  Widget _tag(String label) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
          color: const Color(0xFFF1F5F4),
          borderRadius: BorderRadius.circular(20)),
      child: Text(label,
          style: const TextStyle(fontSize: 11, color: Color(0xFF667A7B))));
}

class _Metric extends StatelessWidget {
  const _Metric({required this.icon, required this.label, required this.value});
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 145,
        child: Row(children: [
          Icon(icon, size: 17, color: const Color(0xFF648185)),
          const SizedBox(width: 8),
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label,
                  style:
                      TextStyle(fontSize: 11, color: Colors.blueGrey.shade600)),
              Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
            ]),
          ),
        ]),
      );
}
