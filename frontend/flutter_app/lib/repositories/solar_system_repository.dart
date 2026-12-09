import '../core/network/api_client.dart';

class SolarSystemRepository {
  const SolarSystemRepository(this._api);
  final ApiClient _api;

  Future<Map<String, dynamic>> get() => _api.getJson('solar-system');

  Future<Map<String, dynamic>> save(Map<String, dynamic> value) =>
      _api.putJson('solar-system', value);
}
