import '../core/network/api_client.dart';

class LocationsRepository {
  const LocationsRepository(this._api);

  final ApiClient _api;

  Future<List<Map<String, dynamic>>> list() async =>
      (await _api.getJsonList('locations')).cast<Map<String, dynamic>>();

  Future<List<Map<String, dynamic>>> search(String query) async =>
      (await _api.getJsonList(
        'locations/search?query=${Uri.encodeQueryComponent(query)}',
      ))
          .cast<Map<String, dynamic>>();

  Future<Map<String, dynamic>> create(Map<String, dynamic> body) =>
      _api.postJson('locations', body);

  Future<void> delete(String id) => _api.delete('locations/$id');
}
