import 'package:flutter/material.dart';

import '../../repositories/solar_system_repository.dart';

class SolarSystemPage extends StatefulWidget {
  const SolarSystemPage({super.key, required this.repository});
  final SolarSystemRepository repository;

  @override
  State<SolarSystemPage> createState() => _SolarSystemPageState();
}

class _SolarSystemPageState extends State<SolarSystemPage> {
  final _formKey = GlobalKey<FormState>();
  final _panels = TextEditingController(text: '8');
  final _watts = TextEditingController(text: '400');
  final _peakHarvestWatts = TextEditingController();
  final _inverter = TextEditingController(text: '3.5');
  final _battery = TextEditingController(text: '5');
  final _tilt = TextEditingController(text: '10');
  final _azimuth = TextEditingController(text: '0');
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final system = await widget.repository.get();
      _panels.text = '${system['panel_count'] ?? 8}';
      _watts.text = '${system['panel_watts'] ?? 400}';
      _peakHarvestWatts.text = '${system['peak_harvest_watts'] ?? ''}';
      _inverter.text = '${system['inverter_kw'] ?? 3.5}';
      _battery.text = '${system['battery_kwh'] ?? 5}';
      _tilt.text = '${system['panel_tilt'] ?? 10}';
      _azimuth.text = '${system['panel_azimuth'] ?? 0}';
    } catch (error) {
      _error = error.toString();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.repository.save({
        'name': 'My solar system',
        'panel_count': int.parse(_panels.text),
        'panel_watts': int.parse(_watts.text),
        'peak_harvest_watts': _peakHarvestWatts.text.trim().isEmpty
            ? null
            : int.parse(_peakHarvestWatts.text),
        'inverter_kw': double.parse(_inverter.text),
        'battery_kwh': double.parse(_battery.text),
        'panel_tilt': int.parse(_tilt.text),
        'panel_azimuth': int.parse(_azimuth.text),
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Solar system saved')),
        );
      }
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String? _number(String? value,
      {required double min, required double max, bool integer = false}) {
    final number = double.tryParse(value ?? '');
    if (number == null ||
        number < min ||
        number > max ||
        (integer && number.truncateToDouble() != number)) {
      return integer
          ? 'Enter a whole number from ${min.toInt()} to ${max.toInt()}'
          : 'Enter a value from $min to $max';
    }
    return null;
  }

  @override
  void dispose() {
    for (final field in [
      _panels,
      _watts,
      _peakHarvestWatts,
      _inverter,
      _battery,
      _tilt,
      _azimuth
    ]) {
      field.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(padding: const EdgeInsets.all(24), children: [
            Text('My solar system',
                style: Theme.of(context)
                    .textTheme
                    .headlineMedium
                    ?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text('Add your equipment so the harvest estimate fits your setup.',
                style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant)),
            const SizedBox(height: 20),
            if (_loading)
              const Center(child: CircularProgressIndicator())
            else
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Form(
                    key: _formKey,
                    child: Column(children: [
                      _field(_panels, 'Number of panels', 'panels',
                          min: 1, max: 500, integer: true),
                      _field(_watts, 'Power per panel', 'watts',
                          min: 50, max: 1000, integer: true),
                      _field(
                        _peakHarvestWatts,
                        'Best actual peak harvest you have seen',
                        'W',
                        min: 0,
                        max: 500000,
                        integer: true,
                        optional: true,
                      ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Text(
                            'For example, 1.4 kW = 1,400 W. This records your measured peak separately from the forecast.',
                            style: TextStyle(
                                fontSize: 12,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant),
                          ),
                        ),
                      ),
                      _field(_inverter, 'Inverter capacity', 'kW',
                          min: 0.1, max: 500),
                      _field(_battery, 'Battery capacity', 'kWh',
                          min: 0, max: 5000),
                      const Divider(height: 28),
                      _field(_tilt, 'Panel tilt (0° is flat)', '°',
                          min: 0, max: 90, integer: true),
                      _field(
                          _azimuth,
                          'Panel direction (0° south, -90° east, 90° west)',
                          '°',
                          min: -180,
                          max: 180,
                          integer: true),
                      if (_error != null) ...[
                        const SizedBox(height: 8),
                        Text(_error!,
                            style: const TextStyle(color: Colors.red)),
                      ],
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: _saving ? null : _save,
                          icon: _saving
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child:
                                      CircularProgressIndicator(strokeWidth: 2))
                              : const Icon(Icons.save_outlined),
                          label: Text(_saving ? 'Saving…' : 'Save my setup'),
                        ),
                      ),
                    ]),
                  ),
                ),
              ),
            const SizedBox(height: 12),
            Text(
                'This setup is saved with your app data. You can change it any time.',
                style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ]),
        ),
      );

  Widget _field(TextEditingController controller, String label, String suffix,
          {required double min,
          required double max,
          bool integer = false,
          bool optional = false}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextFormField(
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(
              decimal: true, signed: true),
          decoration: InputDecoration(
              labelText: label,
              suffixText: suffix,
              border: const OutlineInputBorder()),
          validator: (value) =>
              optional && (value == null || value.trim().isEmpty)
                  ? null
                  : _number(value, min: min, max: max, integer: integer),
        ),
      );
}
