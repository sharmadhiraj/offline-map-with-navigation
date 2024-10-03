import 'package:flutter/material.dart';
import 'package:offline_map_with_navigation/screens/home.dart';
import 'package:offline_map_with_navigation/utils/constants.dart';

void main() {
  runApp(const OfflineMapWithNavigationApp());
}

class OfflineMapWithNavigationApp extends StatelessWidget {
  const OfflineMapWithNavigationApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: Constant.appName,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
        useMaterial3: false,
      ),
      home: const HomeScreen(),
    );
  }
}
