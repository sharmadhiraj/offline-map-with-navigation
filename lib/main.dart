import 'package:material_ui/material_ui.dart';
import 'package:offline_map_with_navigation/data/app_services.dart';
import 'package:offline_map_with_navigation/features/map/map_screen.dart';

const appName = "Offline Map";

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final AppServices services = await AppServices.start();
  runApp(OfflineMapApp(services: services));
}

class OfflineMapApp extends StatelessWidget {
  const OfflineMapApp({required this.services, super.key});

  static const _seedColor = Color(0xFF00897B);

  final AppServices services;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: appName,
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: _seedColor),
      darkTheme: ThemeData(colorSchemeSeed: _seedColor, brightness: Brightness.dark),
      home: MapScreen(services: services),
    );
  }
}
