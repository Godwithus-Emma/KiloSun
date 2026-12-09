import '../core/network/api_client.dart';

class WeatherRepository {
  const WeatherRepository(this._api);

  final ApiClient _api;

  Future<Map<String, dynamic>> forLocation(String locationId,
          {int panelTilt = 10, int panelAzimuth = 0}) =>
      _api.getJson(
          'weather?location_id=${Uri.encodeQueryComponent(locationId)}&panel_tilt=$panelTilt&panel_azimuth=$panelAzimuth');
}
