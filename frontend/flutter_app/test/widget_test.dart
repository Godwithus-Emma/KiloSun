// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:weather_intelligence_app/core/network/api_client.dart';
import 'package:weather_intelligence_app/features/dashboard/dashboard_page.dart';

void main() {
  testWidgets('dashboard shell renders its heading and backend status',
      (tester) async {
    final api = ApiClient(
      baseUrl: 'https://weather.test/api/v1',
      client: MockClient((request) async {
        if (request.url.path.endsWith('/health')) {
          return http.Response(
            jsonEncode({
              'status': 'ok',
              'database': 'connected',
              'environment': 'test',
            }),
            200,
          );
        }
        return http.Response('[]', 200);
      }),
    );
    await tester.pumpWidget(MaterialApp(home: DashboardPage(apiClient: api)));
    await tester.pumpAndSettle();
    expect(find.text('Good day'), findsOneWidget);
    expect(find.text('API is online · database connected'), findsOneWidget);
    expect(find.text('Add a location to get started'), findsOneWidget);
  });
}
