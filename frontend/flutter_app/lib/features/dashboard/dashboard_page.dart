import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/config/app_config.dart';
import '../../core/network/api_client.dart';
import '../../repositories/locations_repository.dart';
import '../../repositories/weather_repository.dart';
import '../history/history_page.dart';
import '../locations/locations_page.dart';
import '../stations/stations_page.dart';
import '../../repositories/solar_system_repository.dart';
import '../../repositories/history_repository.dart';
import 'solar_system_page.dart';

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
  late final SolarSystemRepository _solarRepository =
      SolarSystemRepository(_api);
  late final HistoryRepository _historyRepository = HistoryRepository(_api);
  Future<Map<String, dynamic>?>? _weather;
  Future<Map<String, dynamic>>? _solarSystem;
  Future<Map<String, dynamic>?>? _yesterdayRadiation;
  int _selectedNav = 0;
  int _selectedDay = 0;
  int? _selectedChartHourIndex;
  bool _initialDaySelected = false;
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
    _weather = _loadWeather();
    _solarSystem = _solarRepository.get();
  }

  Future<Map<String, dynamic>?> _loadWeather() async {
    final saved = await _locations.list();
    if (saved.isEmpty) return null;
    final location = saved.firstWhere(
      (item) => item['is_primary'] == true,
      orElse: () => saved.first,
    );
    _yesterdayRadiation = _historyRepository
        .yesterday(location['id'] as String)
        .then<Map<String, dynamic>?>((history) {
      final records = (history['records'] as List<dynamic>? ?? const [])
          .cast<Map<String, dynamic>>();
      final daily = records.where((record) => record['period'] == 'daily');
      return daily.isEmpty ? null : history;
    }).catchError((_) => null);
    final system = await _solarRepository.get();
    return _weatherRepository.forLocation(
      location['id'] as String,
      panelTilt: (system['panel_tilt'] as num?)?.toInt() ?? 10,
      panelAzimuth: (system['panel_azimuth'] as num?)?.toInt() ?? 0,
    );
  }

  void _refresh() => setState(() {
        _initialDaySelected = false;
        _selectedChartHourIndex = null;
        _reloadDashboard();
      });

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
            child: _selectedNav == 5
                ? SolarSystemPage(repository: _solarRepository)
                : _selectedNav == 4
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
                                    const SizedBox(height: 16),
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
                5 => 4,
                _ => 0
              },
              onDestinationSelected: (index) => _selectNav(
                  switch (index) { 1 => 4, 2 => 2, 3 => 3, 4 => 5, _ => 0 }),
              destinations: const [
                NavigationDestination(
                    icon: Icon(Icons.grid_view_rounded), label: 'Home'),
                NavigationDestination(
                    icon: Icon(Icons.location_on_rounded), label: 'Locations'),
                NavigationDestination(
                    icon: Icon(Icons.history_rounded), label: 'History'),
                NavigationDestination(
                    icon: Icon(Icons.radar_rounded), label: 'Stations'),
                NavigationDestination(
                    icon: Icon(Icons.solar_power_rounded), label: 'System'),
              ],
            ),
    );
  }

  Widget _sidebar() => Container(
        width: 236,
        padding: const EdgeInsets.fromLTRB(20, 26, 14, 20),
        decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            border: Border(
                right: BorderSide(
                    color: Theme.of(context).colorScheme.outlineVariant))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(12)),
                child: Icon(Icons.wb_cloudy_rounded,
                    color: Theme.of(context).colorScheme.onPrimaryContainer)),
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
                selectedTileColor:
                    Theme.of(context).colorScheme.primaryContainer,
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
              style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 12)),
        ]),
      );

  Widget _header(bool wide) => Padding(
        padding: EdgeInsets.fromLTRB(wide ? 36 : 20, 22, wide ? 36 : 20, 12),
        child: Row(children: [
          if (!wide)
            Icon(Icons.wb_cloudy_rounded,
                color: Theme.of(context).colorScheme.primary),
          if (!wide) const SizedBox(width: 10),
          if (wide) const Spacer(),
          if (wide)
            Icon(Icons.location_on_outlined,
                size: 18,
                color: Theme.of(context).colorScheme.onSurfaceVariant),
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
            CircleAvatar(
                radius: 17,
                backgroundColor: Theme.of(context).colorScheme.primaryContainer,
                child: Icon(Icons.person_outline_rounded,
                    size: 19,
                    color: Theme.of(context).colorScheme.onPrimaryContainer)),
        ]),
      );

  Widget _intro() =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Solar forecast',
            style: Theme.of(context)
                .textTheme
                .headlineSmall
                ?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.8)),
        const SizedBox(height: 3),
        Text('Weather and estimated energy from your panels.',
            style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant)),
      ]);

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
                          style: TextStyle(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant)),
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
          return FutureBuilder<Map<String, dynamic>>(
            future: _solarSystem,
            builder: (context, systemSnapshot) {
              if (systemSnapshot.connectionState == ConnectionState.waiting) {
                return const Center(
                    child: Padding(
                        padding: EdgeInsets.all(28),
                        child: CircularProgressIndicator()));
              }
              final system = systemSnapshot.data ?? const <String, dynamic>{};
              return _solarDashboard(data, system);
            },
          );
        },
      );

  Widget _solarDashboard(
      Map<String, dynamic> data, Map<String, dynamic> system) {
    final colors = Theme.of(context).colorScheme;
    final darkMode = Theme.of(context).brightness == Brightness.dark;
    final current = data['current'] as Map<String, dynamic>;
    final daily = (data['daily'] as List<dynamic>).cast<Map<String, dynamic>>();
    final hourly =
        (data['hourly'] as List<dynamic>).cast<Map<String, dynamic>>();
    if (daily.isEmpty) return const Text('No forecast days are available.');
    final currentTime = current['time'] as String?;
    final todayKey = currentTime != null && currentTime.length >= 10
        ? currentTime.substring(0, 10)
        : _dateKey(DateTime.now());
    final locationToday = DateTime.tryParse(todayKey) ?? DateTime.now();
    final todayIndex = daily.indexWhere((day) => day['time'] == todayKey);
    if (!_initialDaySelected) {
      _selectedDay = todayIndex >= 0 ? todayIndex : 0;
      _initialDaySelected = true;
    }
    _selectedDay = _selectedDay.clamp(0, daily.length - 1);
    final selected = daily[_selectedDay];
    final selectedDate = selected['time'] as String? ?? '';
    final dayHours = hourly
        .where(
            (hour) => (hour['time'] as String? ?? '').startsWith(selectedDate))
        .toList();
    final panelCount = (system['panel_count'] as num?)?.toInt() ?? 8;
    final panelWatts = (system['panel_watts'] as num?)?.toInt() ?? 400;
    final inverterKw = (system['inverter_kw'] as num?)?.toDouble() ?? 3.5;
    final batteryKwh = (system['battery_kwh'] as num?)?.toDouble() ?? 5;
    final peakHarvestWatts = (system['peak_harvest_watts'] as num?)?.toInt();
    final panelKw = panelCount * panelWatts / 1000;
    final hourlyKw = dayHours.map((hour) {
      final radiation = _radiation(hour);
      return (panelKw * radiation / 1000 * .78).clamp(0, inverterKw).toDouble();
    }).toList();
    final estimatedKwh = hourlyKw.fold<double>(0, (sum, value) => sum + value);
    final peakKw =
        hourlyKw.isEmpty ? 0.0 : hourlyKw.reduce((a, b) => a > b ? a : b);
    final peakRadiation =
        dayHours.map(_radiation).fold<double>(0, (a, b) => a > b ? a : b);
    final todayKwh = todayIndex < 0
        ? null
        : _estimateDay(daily[todayIndex], hourly, panelKw, inverterKw);
    final delta = estimatedKwh - (todayKwh ?? 0);
    final weatherCode = (selected['weather_code'] as num?)?.toInt() ?? 0;
    final isToday = selectedDate == todayKey;
    final stale =
        (data['provider_status'] as Map<String, dynamic>?)?['status'] ==
            'stale';
    final location = data['location'] as Map<String, dynamic>? ?? const {};
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (stale)
        Card(
          color: colors.tertiaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              Icon(Icons.cloud_off_rounded, color: colors.onTertiaryContainer),
              const SizedBox(width: 10),
              Expanded(
                  child: Text(
                'Live weather is unavailable. Showing the saved forecast from ${_shortTime(data['provenance']?['retrieved_local'] as String?)}.',
                style: TextStyle(color: colors.onTertiaryContainer),
              )),
              TextButton(onPressed: _refresh, child: const Text('Retry')),
            ]),
          ),
        ),
      Row(children: [
        Icon(Icons.location_on_outlined,
            size: 18, color: colors.onSurfaceVariant),
        const SizedBox(width: 4),
        Expanded(
            child: Text(location['name'] as String? ?? 'Your location',
                style: const TextStyle(fontWeight: FontWeight.w600))),
        TextButton.icon(
            onPressed: _addLocation,
            icon: const Icon(Icons.edit_location_alt_outlined, size: 18),
            label: const Text('Location')),
      ]),
      const SizedBox(height: 6),
      SizedBox(
          height: 46,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: daily.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final date =
                  DateTime.tryParse(daily[index]['time'] as String? ?? '');
              final label = date == null
                  ? 'Day ${index + 1}'
                  : _dateKey(date) == todayKey
                      ? 'Today'
                      : _dateKey(date) ==
                              _dateKey(
                                  locationToday.add(const Duration(days: 1)))
                          ? 'Tomorrow'
                          : DateFormat('EEE d').format(date);
              return ChoiceChip(
                  label: Text(label),
                  selected: _selectedDay == index,
                  onSelected: (_) => setState(() {
                        _selectedDay = index;
                        _selectedChartHourIndex = null;
                      }));
            },
          )),
      const SizedBox(height: 12),
      Card(
          child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: LinearGradient(
                colors: darkMode
                    ? [colors.surfaceContainerHigh, colors.surface]
                    : [const Color(0xFFFFF5D9), Colors.white],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight)),
        padding: const EdgeInsets.all(20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
                width: 58,
                height: 58,
                decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: darkMode
                        ? const Color(0xFF4A3A1A)
                        : const Color(0xFFFFEAB3)),
                child: Icon(_weatherIcon(weatherCode),
                    size: 37, color: const Color(0xFFE8A526))),
            const SizedBox(width: 14),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text(
                      stale
                          ? 'Saved conditions'
                          : isToday
                              ? 'Right now'
                              : DateFormat('EEEE, d MMM').format(
                                  DateTime.tryParse(selectedDate) ??
                                      DateTime.now()),
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  Text(
                      '${_value(current['temperature_2m'], '°C')} · ${_description((current['weather_code'] as num?)?.toInt() ?? 0)}',
                      style: TextStyle(color: colors.onSurfaceVariant)),
                ])),
            Text(_value(selected['uv_index_max'], ' UV'),
                style: const TextStyle(fontWeight: FontWeight.w700)),
          ]),
          const SizedBox(height: 18),
          const Divider(),
          const SizedBox(height: 12),
          Text('${estimatedKwh.toStringAsFixed(1)} kWh',
              style: Theme.of(context).textTheme.displaySmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: colors.primary,
                  letterSpacing: -1.3)),
          Text(
            isToday
                ? 'Estimated energy for today'
                : 'Estimated energy your panels could produce',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
              builder: (context, constraints) =>
                  Wrap(spacing: 24, runSpacing: 12, children: [
                    _solarMetric(Icons.bolt_rounded, 'Peak power',
                        '${peakKw.toStringAsFixed(1)} kW'),
                    _solarMetric(Icons.wb_sunny_outlined, 'Peak sun intensity',
                        '${peakRadiation.round()} W/m²'),
                    _solarMetric(Icons.battery_charging_full_rounded,
                        'Battery size', '${batteryKwh.toStringAsFixed(1)} kWh'),
                    if (peakHarvestWatts != null)
                      _solarMetric(Icons.bolt_rounded, 'Best observed peak',
                          '${peakHarvestWatts.toString()} W'),
                  ])),
          const SizedBox(height: 16),
          _radiationChart(dayHours, panelKw, inverterKw),
          const SizedBox(height: 10),
          Text(
              'Sunrise ${_shortTime(selected['sunrise'] as String?)}  ·  Sunset ${_shortTime(selected['sunset'] as String?)}',
              style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12)),
        ]),
      )),
      const SizedBox(height: 12),
      Card(
          child: Padding(
              padding: const EdgeInsets.all(18),
              child: Row(children: [
                const Icon(Icons.compare_arrows_rounded,
                    color: Color(0xFF146C75)),
                const SizedBox(width: 12),
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Text(
                          isToday
                              ? 'Today vs yesterday'
                              : 'Today vs ${_selectedDay == 1 ? 'tomorrow' : 'selected day'}',
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                      if (isToday)
                        FutureBuilder<Map<String, dynamic>?>(
                            future: _yesterdayRadiation,
                            builder: (context, yesterdaySnapshot) {
                              final history = yesterdaySnapshot.data;
                              final records =
                                  (history?['records'] as List<dynamic>? ??
                                          const [])
                                      .cast<Map<String, dynamic>>();
                              final yesterdayRecord = records
                                  .cast<Map<String, dynamic>?>()
                                  .firstWhere(
                                      (record) => record?['period'] == 'daily',
                                      orElse: () => null);
                              final values = yesterdayRecord?['values']
                                      as Map<String, dynamic>? ??
                                  const {};
                              final radiationSum =
                                  values['shortwave_radiation_sum'];
                              final yesterday = radiationSum is num
                                  ? radiationSum / 3.6 * panelKw * .78
                                  : null;
                              final sourceDetail = (history?['provider_status']
                                      as Map<String, dynamic>?)?['detail']
                                  as String?;
                              final todayText =
                                  todayKwh?.toStringAsFixed(1) ?? 'unavailable';
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Today $todayText kWh  ·  Yesterday ${yesterdaySnapshot.connectionState == ConnectionState.waiting ? '…' : yesterday == null ? 'not available yet' : '${yesterday.toStringAsFixed(1)} kWh'}',
                                    style: TextStyle(
                                        color: colors.onSurfaceVariant,
                                        fontSize: 13),
                                  ),
                                  if (yesterday != null &&
                                      sourceDetail != null &&
                                      sourceDetail.contains('saved forecast'))
                                    Text(sourceDetail,
                                        style: TextStyle(
                                            color: colors.onSurfaceVariant,
                                            fontSize: 11)),
                                ],
                              );
                            })
                      else
                        Text(
                            'Today: ${todayKwh?.toStringAsFixed(1) ?? 'unavailable'} kWh   ·   ${_selectedDay == todayIndex + 1 ? 'Tomorrow' : 'Selected'}: ${estimatedKwh.toStringAsFixed(1)} kWh',
                            style: TextStyle(
                                color: colors.onSurfaceVariant, fontSize: 13)),
                    ])),
                if (!isToday)
                  Text('${delta >= 0 ? '+' : ''}${delta.toStringAsFixed(1)}',
                      style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: delta >= 0
                              ? Colors.green.shade700
                              : Colors.deepOrange.shade700)),
              ]))),
      const SizedBox(height: 8),
      Card(
          child: ListTile(
        leading:
            const Icon(Icons.solar_power_rounded, color: Color(0xFF146C75)),
        title: Text('$panelCount panels · ${(panelKw).toStringAsFixed(1)} kWp'),
        subtitle: Text(
            '${inverterKw.toStringAsFixed(1)} kW inverter · ${batteryKwh.toStringAsFixed(1)} kWh battery'),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () => _selectNav(5),
      )),
      const SizedBox(height: 10),
      Text(
          'Estimate uses Open-Meteo solar radiation, a 78% system efficiency assumption, and inverter clipping. It is a forecast, not measured inverter output. Weather by Open-Meteo · CC BY 4.0.',
          style: TextStyle(fontSize: 11, color: colors.onSurfaceVariant)),
    ]);
  }

  double _estimateDay(Map<String, dynamic> day,
      List<Map<String, dynamic>> hours, double panelKw, double inverterKw) {
    final date = day['time'] as String? ?? '';
    return hours
        .where((hour) => (hour['time'] as String? ?? '').startsWith(date))
        .fold<double>(0, (sum, hour) {
      final radiation = _radiation(hour);
      return sum + (panelKw * radiation / 1000 * .78).clamp(0, inverterKw);
    });
  }

  Widget _solarMetric(IconData icon, String label, String value) => SizedBox(
      width: 170,
      child: Row(children: [
        Icon(icon, color: const Color(0xFFB77A12), size: 20),
        const SizedBox(width: 8),
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label,
              style: TextStyle(
                  fontSize: 11,
                  color: Theme.of(context).colorScheme.onSurfaceVariant)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w700))
        ])),
      ]));

  Widget _radiationChart(
      List<Map<String, dynamic>> hours, double panelKw, double inverterKw) {
    final daylight = hours.where((hour) => _radiation(hour) > 0).toList();
    final points = daylight.isEmpty ? hours : daylight;
    final maxValue =
        points.map(_radiation).fold<double>(1, (a, b) => a > b ? a : b);
    final peakValue =
        points.map(_radiation).fold<double>(0, (a, b) => a > b ? a : b);
    final peakIndex = points.isEmpty
        ? 0
        : points.indexWhere((hour) => _radiation(hour) == peakValue);
    final selectedIndex = _selectedChartHourIndex != null &&
            _selectedChartHourIndex! < points.length
        ? _selectedChartHourIndex!
        : peakIndex;
    final selected = points.isEmpty ? null : points[selectedIndex];
    final selectedRadiation = selected == null ? 0.0 : _radiation(selected);
    final selectedPowerKw = selected == null
        ? 0.0
        : (panelKw * selectedRadiation / 1000 * .78)
            .clamp(0, inverterKw)
            .toDouble();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Hourly solar profile',
          style: TextStyle(
              fontWeight: FontWeight.w700,
              color: Theme.of(context).colorScheme.onSurface)),
      const SizedBox(height: 2),
      Text('Bars show sunlight. Tap a bar for estimated panel output.',
          style: TextStyle(
              fontSize: 11,
              color: Theme.of(context).colorScheme.onSurfaceVariant)),
      const SizedBox(height: 8),
      SizedBox(
        height: 74,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (var index = 0; index < points.length; index++)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Tooltip(
                    message: _hourTooltip(points[index], panelKw, inverterKw),
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: () =>
                            setState(() => _selectedChartHourIndex = index),
                        borderRadius: BorderRadius.circular(5),
                        child: Align(
                          alignment: Alignment.bottomCenter,
                          child: Container(
                            height:
                                (58 * (_radiation(points[index]) / maxValue))
                                    .clamp(3, 58),
                            decoration: BoxDecoration(
                              color: index == selectedIndex
                                  ? const Color(0xFF146C75)
                                  : const Color(0xFFF0B638),
                              borderRadius: BorderRadius.circular(5),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
      if (selected != null) ...[
        const SizedBox(height: 10),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Wrap(spacing: 18, runSpacing: 6, children: [
            _chartDetail('Hour', _shortTime(selected['time'] as String?)),
            _chartDetail('Sunlight', '${selectedRadiation.round()} W/m²'),
            _chartDetail('Est. power', '${(selectedPowerKw * 1000).round()} W'),
            _chartDetail(
                'Est. this hour', '${selectedPowerKw.toStringAsFixed(2)} kWh'),
          ]),
        ),
      ],
    ]);
  }

  String _hourTooltip(
      Map<String, dynamic> hour, double panelKw, double inverterKw) {
    final radiation = _radiation(hour);
    final powerKw = (panelKw * radiation / 1000 * .78).clamp(0, inverterKw);
    return '${_shortTime(hour['time'] as String?)} · ${radiation.round()} W/m² · ${(powerKw * 1000).round()} W estimated';
  }

  Widget _chartDetail(String label, String value) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label,
              style: TextStyle(
                  fontSize: 11,
                  color: Theme.of(context).colorScheme.onSurfaceVariant)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
        ],
      );

  double _radiation(Map<String, dynamic> hour) =>
      ((hour['global_tilted_irradiance'] ?? hour['shortwave_radiation'])
              as num?)
          ?.toDouble() ??
      0;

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

  String _value(Object? value, String unit) =>
      value is num ? '${value.round()}$unit' : '—';

  String _dateKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  String _shortTime(String? value) {
    if (value == null) return '—';
    final marker = value.indexOf('T');
    if (marker >= 0 && value.length >= marker + 6) {
      return value.substring(marker + 1, marker + 6);
    }
    final parsed = DateTime.tryParse(value);
    return parsed == null ? value : DateFormat('HH:mm').format(parsed);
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
}
