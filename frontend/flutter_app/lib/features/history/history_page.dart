import 'package:flutter/material.dart';

import '../../core/config/app_config.dart';
import '../../core/network/api_client.dart';
import '../../repositories/history_repository.dart';
import '../../repositories/locations_repository.dart';

class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key});

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  late final ApiClient _api = ApiClient(baseUrl: AppConfig.apiBaseUrl);
  late final LocationsRepository _locations = LocationsRepository(_api);
  late final HistoryRepository _history = HistoryRepository(_api);
  late final Future<List<Map<String, dynamic>>> _locationsFuture =
      _locations.list();
  Map<String, dynamic>? _selectedLocation;
  Map<String, dynamic>? _result;
  DateTime? _compareDateA;
  DateTime? _compareDateB;
  Map<String, dynamic>? _compareResultA;
  Map<String, dynamic>? _compareResultB;
  DateTimeRange? _range;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _api.close();
    super.dispose();
  }

  Future<void> _loadRange(DateTimeRange range) async {
    final location = _selectedLocation;
    if (location == null) return;
    setState(() {
      _loading = true;
      _error = null;
      _range = range;
      _compareResultA = null;
      _compareResultB = null;
    });
    try {
      final result = await _history.range(
        locationId: location['id'] as String,
        startDate: range.start,
        endDate: range.end,
      );
      if (mounted) setState(() => _result = result);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _chooseDates() async {
    final now = DateTime.now();
    final initial = _range ??
        DateTimeRange(
          start: DateTime(now.year, now.month, now.day)
              .subtract(const Duration(days: 2)),
          end: DateTime(now.year, now.month, now.day)
              .subtract(const Duration(days: 1)),
        );
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(1940),
      lastDate: now.subtract(const Duration(days: 1)),
      initialDateRange: initial,
      helpText: 'Choose up to 31 days',
    );
    if (picked != null) await _loadRange(picked);
  }

  Future<void> _loadYesterday() async {
    final location = _selectedLocation;
    if (location == null) return;
    setState(() {
      _loading = true;
      _error = null;
      _compareResultA = null;
      _compareResultB = null;
    });
    try {
      final result = await _history.yesterday(location['id'] as String);
      if (mounted) setState(() => _result = result);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _compareDates() async {
    final location = _selectedLocation;
    if (location == null) return;
    final yesterday = DateTime.now().subtract(const Duration(days: 1));
    final first = await showDatePicker(
      context: context,
      initialDate: _compareDateA ?? yesterday.subtract(const Duration(days: 7)),
      firstDate: DateTime(1940),
      lastDate: DateTime(yesterday.year, yesterday.month, yesterday.day),
      helpText: 'Choose the first date',
    );
    if (first == null || !mounted) return;
    final second = await showDatePicker(
      context: context,
      initialDate: _compareDateB ?? yesterday,
      firstDate: DateTime(1940),
      lastDate: DateTime(yesterday.year, yesterday.month, yesterday.day),
      helpText: 'Choose the second date',
    );
    if (second == null) return;
    setState(() {
      _loading = true;
      _error = null;
      _result = null;
      _compareResultA = null;
      _compareResultB = null;
      _compareDateA = first;
      _compareDateB = second;
    });
    try {
      final results = await Future.wait([
        _history.range(
            locationId: location['id'] as String,
            startDate: first,
            endDate: first),
        _history.range(
            locationId: location['id'] as String,
            startDate: second,
            endDate: second),
      ]);
      if (mounted) {
        setState(() {
          _compareResultA = results[0];
          _compareResultB = results[1];
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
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
                final items = snapshot.data ?? [];
                if (items.isEmpty) {
                  return const Center(
                      child: Text('Add a location to view its history.'));
                }
                _selectedLocation ??= items.firstWhere(
                  (item) => item['is_primary'] == true,
                  orElse: () => items.first,
                );
                return _content(items);
              },
            ),
          ),
        ),
      );

  Widget _content(List<Map<String, dynamic>> locations) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Weather history',
              style: Theme.of(context)
                  .textTheme
                  .headlineMedium
                  ?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 5),
          Text('Review saved weather records and model reanalysis.',
              style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant)),
          const SizedBox(height: 20),
          Wrap(
              spacing: 10,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: 230,
                  child: DropdownButtonFormField<String>(
                    value: _selectedLocation!['id'] as String,
                    decoration: const InputDecoration(
                        labelText: 'Location', border: OutlineInputBorder()),
                    items: [
                      for (final location in locations)
                        DropdownMenuItem(
                            value: location['id'] as String,
                            child: Text(location['name'] as String)),
                    ],
                    onChanged: (id) {
                      setState(() {
                        _selectedLocation =
                            locations.firstWhere((item) => item['id'] == id);
                        _result = null;
                        _compareResultA = null;
                        _compareResultB = null;
                      });
                    },
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: _loading ? null : _chooseDates,
                  icon: const Icon(Icons.date_range_rounded),
                  label: Text(_range == null
                      ? 'Choose dates'
                      : '${_date(_range!.start)} – ${_date(_range!.end)}'),
                ),
                FilledButton.tonalIcon(
                  onPressed: _loading ? null : _loadYesterday,
                  icon: const Icon(Icons.history_rounded),
                  label: const Text("Yesterday's report"),
                ),
                OutlinedButton.icon(
                  onPressed: _loading ? null : _compareDates,
                  icon: const Icon(Icons.compare_arrows_rounded),
                  label: Text(_compareDateA == null || _compareDateB == null
                      ? 'Compare dates'
                      : '${_date(_compareDateA!)} vs ${_date(_compareDateB!)}'),
                ),
              ]),
          const SizedBox(height: 20),
          if (_loading) const LinearProgressIndicator(),
          if (_error != null) _notice(Icons.cloud_off_outlined, _error!),
          if (_compareResultA != null && _compareResultB != null)
            _comparisonResult(_compareResultA!, _compareResultB!),
          if (!_loading && _result == null && _error == null)
            _notice(Icons.insights_outlined,
                'Choose a date range to load historical data.'),
          if (_result case final result?) _historyResult(result),
        ],
      );

  Widget _historyResult(Map<String, dynamic> result) {
    final provenance = result['provenance'] as Map<String, dynamic>;
    final records =
        (result['records'] as List<dynamic>).cast<Map<String, dynamic>>();
    final hourly = records.where((item) => item['period'] == 'hourly').toList();
    final daily = records.where((item) => item['period'] == 'daily').toList();
    return Expanded(
      child: ListView(children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(children: [
              const Icon(Icons.info_outline_rounded, color: Color(0xFF146C75)),
              const SizedBox(width: 12),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text('${provenance['product']} · Reanalysis',
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 4),
                    Text(provenance['classification'] as String? ?? '',
                        style: TextStyle(
                            fontSize: 12,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant)),
                  ])),
            ]),
          ),
        ),
        if (daily.isNotEmpty) ...[
          const SizedBox(height: 14),
          const Text('Daily summary',
              style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          for (final item in daily) _dailyRecord(item),
        ],
        if (hourly.isNotEmpty) ...[
          const SizedBox(height: 14),
          const Text('Hourly temperature',
              style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          _temperatureChart(hourly),
          const SizedBox(height: 12),
          Card(
              child: Column(children: [
            for (final item in hourly) _hourlyRecord(item),
          ])),
        ],
        if (records.isEmpty)
          _notice(Icons.event_busy_outlined,
              'No records are available for this date yet.'),
        const SizedBox(height: 12),
        Text(
            'Data: Open-Meteo · CC BY 4.0 · Retrieval ${_time(provenance['retrieved_local'] as String?)}',
            style: TextStyle(
                fontSize: 11,
                color: Theme.of(context).colorScheme.onSurfaceVariant)),
      ]),
    );
  }

  Widget _comparisonResult(
      Map<String, dynamic> first, Map<String, dynamic> second) {
    Map<String, dynamic>? daily(Map<String, dynamic> response) {
      final records =
          (response['records'] as List<dynamic>).cast<Map<String, dynamic>>();
      for (final record in records) {
        if (record['period'] == 'daily') return record;
      }
      return null;
    }

    final a = daily(first);
    final b = daily(second);
    final va = a?['values'] as Map<String, dynamic>? ?? {};
    final vb = b?['values'] as Map<String, dynamic>? ?? {};
    Widget dateColumn(String title, Map<String, dynamic> values) => Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Text('Low: ${_number(values['temperature_2m_min'])} °C'),
            Text('High: ${_number(values['temperature_2m_max'])} °C'),
            Text('Rain: ${_number(values['precipitation_sum'])} mm'),
            Text(
                'Max rain chance: ${_number(values['precipitation_probability_max'])}%'),
          ]),
        );

    return Expanded(
      child: ListView(children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Historical date comparison',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
              const SizedBox(height: 5),
              Text(
                  'Open-Meteo reanalysis · ${_selectedLocation?['name'] ?? ''}',
                  style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.onSurfaceVariant)),
              const SizedBox(height: 14),
              Row(children: [
                dateColumn(
                    _compareDateA == null
                        ? 'First date'
                        : _date(_compareDateA!),
                    va),
                const SizedBox(width: 18),
                dateColumn(
                    _compareDateB == null
                        ? 'Second date'
                        : _date(_compareDateB!),
                    vb),
              ]),
              if (a == null || b == null) ...[
                const SizedBox(height: 10),
                const Text('One or both selected dates have no daily record.'),
              ],
              const SizedBox(height: 10),
              Text(
                  'Reanalysis is a model reconstruction, not an instrument observation.',
                  style: TextStyle(
                      fontSize: 11,
                      color: Theme.of(context).colorScheme.onSurfaceVariant)),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _dailyRecord(Map<String, dynamic> record) {
    final values = record['values'] as Map<String, dynamic>;
    return Card(
        child: ListTile(
      leading:
          const Icon(Icons.calendar_month_outlined, color: Color(0xFF146C75)),
      title: Text(
          '${_number(values['temperature_2m_min'])}° to ${_number(values['temperature_2m_max'])}°'),
      subtitle: Text(
          'Rain: ${_number(values['precipitation_sum'])} mm · ${_dateTime(record['valid_at'] as String?)}'),
    ));
  }

  Widget _hourlyRecord(Map<String, dynamic> record) {
    final values = record['values'] as Map<String, dynamic>;
    return ListTile(
      dense: true,
      leading: const Icon(Icons.schedule_rounded, size: 18),
      title: Text(
          '${_time(record['valid_at_local'] as String?)}  ·  ${_number(values['temperature_2m'])}°'),
      subtitle: Text(
          'Rain ${_number(values['precipitation'])} mm  ·  Humidity ${_number(values['relative_humidity_2m'])}%'),
    );
  }

  Widget _temperatureChart(List<Map<String, dynamic>> records) {
    final values = records
        .map((record) =>
            (record['values'] as Map<String, dynamic>)['temperature_2m'])
        .whereType<num>()
        .map((value) => value.toDouble())
        .toList();
    if (values.length < 2) return const SizedBox.shrink();
    final min = values.reduce((a, b) => a < b ? a : b);
    final max = values.reduce((a, b) => a > b ? a : b);
    return Semantics(
      label:
          'Hourly temperature trend from ${min.toStringAsFixed(1)} to ${max.toStringAsFixed(1)} degrees Celsius',
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: SizedBox(
            height: 150,
            child: CustomPaint(
              painter: _TemperatureChartPainter(
                values,
                Theme.of(context).colorScheme.primary,
                Theme.of(context).colorScheme.outlineVariant,
              ),
              child: const SizedBox.expand(),
            ),
          ),
        ),
      ),
    );
  }

  Widget _notice(IconData icon, String text) => Card(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(children: [
            Icon(icon, color: const Color(0xFF146C75)),
            const SizedBox(width: 12),
            Expanded(child: Text(text))
          ]),
        ),
      );

  String _date(DateTime value) =>
      '${value.year}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';
  String _number(Object? value) =>
      value is num ? value.toStringAsFixed(1) : '—';
  String _dateTime(String? value) =>
      value == null ? '—' : value.split('T').first;
  String _time(String? value) {
    if (value == null) return '—';
    final local = value.contains('T') ? value.split('T').last : value;
    return local.length >= 5 ? local.substring(0, 5) : local;
  }
}

class _TemperatureChartPainter extends CustomPainter {
  const _TemperatureChartPainter(this.values, this.color, this.gridColor);
  final List<double> values;
  final Color color;
  final Color gridColor;

  @override
  void paint(Canvas canvas, Size size) {
    const inset = 8.0;
    final plot = Rect.fromLTWH(
        inset, inset, size.width - inset * 2, size.height - inset * 2);
    final grid = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (var row = 0; row < 4; row++) {
      final y = plot.top + plot.height * row / 3;
      canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), grid);
    }
    final min = values.reduce((a, b) => a < b ? a : b);
    final max = values.reduce((a, b) => a > b ? a : b);
    final span = max - min == 0 ? 1.0 : max - min;
    final path = Path();
    for (var i = 0; i < values.length; i++) {
      final x = plot.left + plot.width * i / (values.length - 1);
      final y = plot.bottom - (values[i] - min) / span * plot.height;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..strokeWidth = 2.5
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round);
    for (var i = 0; i < values.length; i++) {
      final x = plot.left + plot.width * i / (values.length - 1);
      final y = plot.bottom - (values[i] - min) / span * plot.height;
      canvas.drawCircle(Offset(x, y), 3, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(covariant _TemperatureChartPainter oldDelegate) =>
      oldDelegate.values != values ||
      oldDelegate.color != color ||
      oldDelegate.gridColor != gridColor;
}
