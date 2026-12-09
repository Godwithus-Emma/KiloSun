import 'package:flutter/material.dart';

import '../features/dashboard/dashboard_page.dart';

class WeatherApp extends StatelessWidget {
  const WeatherApp({super.key});

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF146C75);
    final lightColors =
        ColorScheme.fromSeed(seedColor: seed, brightness: Brightness.light);
    final darkColors =
        ColorScheme.fromSeed(seedColor: seed, brightness: Brightness.dark);
    return MaterialApp(
      title: 'Weather Intelligence',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: lightColors,
        scaffoldBackgroundColor: const Color(0xFFF4F7F7),
        cardTheme: CardThemeData(
          color: Colors.white,
          elevation: 0,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        ),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme: darkColors,
        scaffoldBackgroundColor: const Color(0xFF0E1516),
        cardTheme: CardThemeData(
          color: const Color(0xFF182223),
          elevation: 0,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFF182223),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      home: const DashboardPage(),
    );
  }
}
