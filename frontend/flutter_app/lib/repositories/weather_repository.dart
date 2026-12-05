import '../core/network/api_client.dart';

class WeatherRepository {
  const WeatherRepository(this._api);

  final ApiClient _api;

  Future<Map<String, dynamic>> forLocation(String locationId) => _api
      .getJson('weather?location_id=${Uri.encodeQueryComponent(locationId)}');
}
