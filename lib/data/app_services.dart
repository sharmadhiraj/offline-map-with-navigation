import 'package:offline_map_with_navigation/data/area_downloader.dart';
import 'package:offline_map_with_navigation/data/area_repository.dart';
import 'package:offline_map_with_navigation/data/area_storage.dart';
import 'package:offline_map_with_navigation/data/location_tracker.dart';
import 'package:offline_map_with_navigation/data/map_style.dart';
import 'package:offline_map_with_navigation/data/open_free_map.dart';
import 'package:offline_map_with_navigation/data/route_planner.dart';

/// Everything the screens share, created once at start.
class AppServices {
  AppServices({required this.style, required this.repository, OpenFreeMap? openFreeMap, LocationTracker? tracker})
    : openFreeMap = openFreeMap ?? OpenFreeMap(),
      tracker = tracker ?? LocationTracker() {
    downloader = AreaDownloader(repository: repository, openFreeMap: this.openFreeMap);
    planner = RoutePlanner(repository);
    tileProvider = AreaTileProvider(repository: repository, openFreeMap: this.openFreeMap);
  }

  static Future<AppServices> start() async {
    final repository = AreaRepository(AreaStorage.forPlatform());
    final (MapStyle style, _) = await (MapStyle.load(), repository.load()).wait;
    return AppServices(style: style, repository: repository);
  }

  final MapStyle style;
  final AreaRepository repository;
  final OpenFreeMap openFreeMap;
  final LocationTracker tracker;
  late final AreaDownloader downloader;
  late final RoutePlanner planner;
  late final AreaTileProvider tileProvider;
}
