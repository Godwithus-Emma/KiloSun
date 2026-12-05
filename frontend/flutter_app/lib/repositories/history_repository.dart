import '../core/network/api_client.dart';

class HistoryRepository {
  const HistoryRepository(this._api);

  final ApiClient _api;

  Future<Map<String, dynamic>> range({
    required String locationId,
    required DateTime startDate,
    required DateTime endDate,
  }) {
    final start = _date(startDate);
    final end = _date(endDate);
    return _api.getJson(
      'weather/history?location_id=${Uri.encodeQueryComponent(locationId)}&start_date=$start&end_date=$end',
    );
  }

  Future<Map<String, dynamic>> yesterday(String locationId) => _api.getJson(
        'weather/yesterday?location_id=${Uri.encodeQueryComponent(locationId)}',
      );

  String _date(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
}
