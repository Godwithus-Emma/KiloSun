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
import 'package:weather_intelligence_app/features/dashboard/solar_system_page.dart';
import 'package:weather_intelligence_app/repositories/solar_system_repository.dart';

void main() {
  testWidgets('dashboard shell renders the solar first home screen',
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
        if (request.url.path.endsWith('/solar-system')) {
          return http.Response('{}', 200);
        }
        return http.Response('[]', 200);
      }),
    );
    await tester.pumpWidget(MaterialApp(home: DashboardPage(apiClient: api)));
    await tester.pumpAndSettle();
    expect(find.text('Solar forecast'), findsOneWidget);
    expect(find.text('Add a location to get started'), findsOneWidget);
  });

  testWidgets('add location opens a usable map dialog', (tester) async {
    await tester.binding.setSurfaceSize(const Size(393, 852));
    var saved = false;
    var searched = false;
    const location = {
      'id': 'test-location-id',
      'name': 'Lagos home',
      'latitude': 6.5244,
      'longitude': 3.3792,
      'timezone': 'Africa/Lagos',
      'country': 'Nigeria',
      'region': 'Lagos',
      'city': 'Lagos',
      'elevation': 41.0,
      'is_primary': true,
      'is_active': true,
      'created_at': '2026-12-05T00:00:00Z',
    };
    final api = ApiClient(
      baseUrl: 'https://weather.test/api/v1',
      client: MockClient((request) async {
        if (request.method == 'POST' &&
            request.url.path.endsWith('/locations')) {
          saved = true;
          return http.Response(jsonEncode(location), 201);
        }
        if (request.method == 'GET' &&
            request.url.path.endsWith('/locations')) {
          return http.Response(jsonEncode(saved ? [location] : []), 200);
        }
        if (request.method == 'GET' &&
            request.url.path.endsWith('/locations/search')) {
          searched = true;
          return http.Response(
            jsonEncode([
              {
                'name': '12 Broad Street',
                'label': '12 Broad Street, Lagos Island, Lagos, Nigeria',
                'latitude': 6.4541,
                'longitude': 3.3947,
                'country': 'Nigeria',
                'country_code': 'NG',
                'admin1': 'Lagos',
                'city': 'Lagos Island',
                'street': 'Broad Street',
                'housenumber': '12',
                'postcode': null,
                'timezone': null,
                'elevation': null,
              }
            ]),
            200,
          );
        }
        if (request.url.path.endsWith('/health')) {
          return http.Response('{"status":"ok","database":"connected"}', 200);
        }
        return http.Response('{}', 200);
      }),
    );
    await tester.pumpWidget(MaterialApp(home: DashboardPage(apiClient: api)));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'dashboard layout');

    await tester.tap(find.text('Locations').first);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'locations layout');
    await tester.tap(find.text('Add location').first);
    await tester.pumpAndSettle();
    expect(find.text('Add a location'), findsOneWidget);
    expect(find.text('Use my current location'), findsOneWidget);
    expect(find.text('Search a place'), findsOneWidget);
    expect(find.text('Save location'), findsOneWidget);
    expect(tester.takeException(), isNull, reason: 'dialog layout');

    await tester.enterText(
      find.widgetWithText(TextField, 'Search a place'),
      '12 Broad Street',
    );
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(searched, isTrue);
    expect(
      find.text('12 Broad Street, Lagos Island, Lagos, Nigeria'),
      findsOneWidget,
    );
    await tester.tap(
      find.text('12 Broad Street, Lagos Island, Lagos, Nigeria'),
    );
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextField>(
            find.widgetWithText(TextField, 'Location name'),
          )
          .controller!
          .text,
      '12 Broad Street',
    );
    await tester.tap(find.text('Save location'));
    await tester.pumpAndSettle();
    expect(saved, isTrue);
    expect(find.text('Lagos home'), findsOneWidget);
    expect(find.text('Add a location'), findsNothing);
    expect(tester.takeException(), isNull, reason: 'saved location layout');
    await tester.pumpWidget(const SizedBox.shrink());
    api.close();
    await tester.binding.setSurfaceSize(null);
  });

  testWidgets('solar system stores the best observed peak in watts',
      (tester) async {
    Map<String, dynamic>? saved;
    final api = ApiClient(
      baseUrl: 'https://weather.test/api/v1',
      client: MockClient((request) async {
        if (request.method == 'GET') {
          return http.Response(
            jsonEncode({
              'name': 'My solar system',
              'panel_count': 6,
              'panel_watts': 450,
              'peak_harvest_watts': 1400,
              'inverter_kw': 4.2,
              'battery_kwh': 5,
              'panel_tilt': 10,
              'panel_azimuth': 0,
              'id': 'solar-system-id',
              'updated_at': '2026-12-09T00:00:00Z',
            }),
            200,
          );
        }
        saved = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response(
            jsonEncode({
              ...saved!,
              'id': 'solar-system-id',
              'updated_at': '2026-12-09T00:00:00Z'
            }),
            200);
      }),
    );
    await tester.pumpWidget(MaterialApp(
      home: SolarSystemPage(repository: SolarSystemRepository(api)),
    ));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextFormField>(find.widgetWithText(
            TextFormField,
            'Best actual peak harvest you have seen',
          ))
          .controller!
          .text,
      '1400',
    );
    final saveButton = find.text('Save my setup');
    await tester.ensureVisible(saveButton);
    await tester.pumpAndSettle();
    await tester.tap(saveButton);
    await tester.pumpAndSettle();
    expect(saved?['panel_count'], 6);
    expect(saved?['peak_harvest_watts'], 1400);
    await tester.pumpWidget(const SizedBox.shrink());
    api.close();
  });
}
