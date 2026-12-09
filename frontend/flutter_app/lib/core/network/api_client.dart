import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'api_exception.dart';

class ApiClient {
  ApiClient({required this.baseUrl, http.Client? client})
      : _client = client ?? http.Client();

  final String baseUrl;
  final http.Client _client;

  Future<Map<String, dynamic>> getJson(String path) async {
    final uri = Uri.parse('$baseUrl/$path');
    try {
      final response =
          await _client.get(uri).timeout(const Duration(seconds: 12));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ApiException(_errorMessage(response),
            statusCode: response.statusCode);
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        throw const ApiException(
            'The weather service returned an unexpected response.');
      }
      return decoded;
    } on TimeoutException {
      throw const ApiException('The weather service took too long to respond.');
    } on http.ClientException {
      throw const ApiException('Could not reach the weather service.');
    } on FormatException {
      throw const ApiException('The weather service returned invalid data.');
    }
  }

  Future<List<dynamic>> getJsonList(String path) async {
    final uri = Uri.parse('$baseUrl/$path');
    try {
      final response =
          await _client.get(uri).timeout(const Duration(seconds: 12));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ApiException(_errorMessage(response),
            statusCode: response.statusCode);
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! List<dynamic>) {
        throw const ApiException(
            'The weather service returned an unexpected response.');
      }
      return decoded;
    } on TimeoutException {
      throw const ApiException('The weather service took too long to respond.');
    } on http.ClientException {
      throw const ApiException('Could not reach the weather service.');
    } on FormatException {
      throw const ApiException('The weather service returned invalid data.');
    }
  }

  Future<Map<String, dynamic>> postJson(
          String path, Map<String, dynamic> body) =>
      _sendJson('POST', path, body: body);

  Future<Map<String, dynamic>> patchJson(
          String path, Map<String, dynamic> body) =>
      _sendJson('PATCH', path, body: body);

  Future<Map<String, dynamic>> putJson(
          String path, Map<String, dynamic> body) =>
      _sendJson('PUT', path, body: body);

  Future<void> delete(String path) async {
    try {
      final response =
          await _client.delete(Uri.parse('$baseUrl/$path')).timeout(
                const Duration(seconds: 12),
              );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ApiException(_errorMessage(response),
            statusCode: response.statusCode);
      }
    } on TimeoutException {
      throw const ApiException('The weather service took too long to respond.');
    } on http.ClientException {
      throw const ApiException('Could not reach the weather service.');
    }
  }

  Future<Map<String, dynamic>> _sendJson(String method, String path,
      {Map<String, dynamic>? body}) async {
    final uri = Uri.parse('$baseUrl/$path');
    try {
      final response = switch (method) {
        'POST' => await _client
            .post(uri,
                headers: {'content-type': 'application/json'},
                body: jsonEncode(body))
            .timeout(const Duration(seconds: 12)),
        'PATCH' => await _client
            .patch(uri,
                headers: {'content-type': 'application/json'},
                body: jsonEncode(body))
            .timeout(const Duration(seconds: 12)),
        'PUT' => await _client
            .put(uri,
                headers: {'content-type': 'application/json'},
                body: jsonEncode(body))
            .timeout(const Duration(seconds: 12)),
        _ => throw ArgumentError.value(method, 'method', 'Unsupported method'),
      };
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ApiException('The weather service returned an error.',
            statusCode: response.statusCode);
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        throw const ApiException(
            'The weather service returned an unexpected response.');
      }
      return decoded;
    } on TimeoutException {
      throw const ApiException('The weather service took too long to respond.');
    } on http.ClientException {
      throw const ApiException('Could not reach the weather service.');
    } on FormatException {
      throw const ApiException('The weather service returned invalid data.');
    }
  }

  String _errorMessage(http.Response response) {
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic> && decoded['detail'] is String) {
        return decoded['detail'] as String;
      }
    } on FormatException {
      // Fall back to a safe generic message for non-JSON API errors.
    }
    return 'The weather service returned an error.';
  }

  void close() => _client.close();
}
