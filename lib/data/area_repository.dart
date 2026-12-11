import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';
import 'package:offline_map_with_navigation/data/area_storage.dart';
import 'package:offline_map_with_navigation/models/map_area.dart';
import 'package:offline_map_with_navigation/models/place.dart';
import 'package:offline_map_with_navigation/models/road_line.dart';
import 'package:offline_map_with_navigation/models/tile_coordinate.dart';

/// Downloaded areas: their tiles for the map, road lines for routing and names for search.
class AreaRepository extends ChangeNotifier {
  AreaRepository(this.storage);

  static const _indexPath = "areas.json";

  final AreaStorage storage;
  List<MapArea> _areas = [];
  List<Place>? _places;

  List<MapArea> get areas => List.unmodifiable(_areas);

  Future<void> load() async {
    final Uint8List? bytes = await storage.read(_indexPath);
    if (bytes == null) return;
    _areas = MapArea.parseList(jsonDecode(utf8.decode(bytes)));
    notifyListeners();
  }

  MapArea? areaAt(LatLng point) => _areas.where((area) => area.contains(point)).firstOrNull;

  Future<Uint8List?> readTile(TileCoordinate tile) async {
    for (final MapArea area in _areas) {
      if (!area.hasTile(tile.z, tile.x, tile.y)) continue;
      final Uint8List? bytes = await storage.read(tilePath(area.id, tile));
      if (bytes != null) return bytes;
    }
    return null;
  }

  static String tilePath(String areaId, TileCoordinate tile) => "areas/$areaId/tiles/${tile.path}.pbf";

  static String roadsPath(String areaId) => "areas/$areaId/roads.bin";

  static String placesPath(String areaId) => "areas/$areaId/places.json";

  Future<void> add(MapArea area) async {
    _areas = [..._areas.where((existing) => existing.id != area.id), area];
    await _saveIndex();
  }

  Future<void> delete(MapArea area) async {
    _areas = _areas.where((existing) => existing.id != area.id).toList();
    await _saveIndex();
    await storage.deleteFolder(area.folder);
  }

  Future<List<RoadLine>> roadLines() async {
    final lines = <RoadLine>[];
    for (final MapArea area in _areas) {
      final Uint8List? bytes = await storage.read(roadsPath(area.id));
      if (bytes != null) lines.addAll(RoadLine.decodeList(bytes));
    }
    return lines;
  }

  Future<List<Place>> places() async {
    final List<Place>? cached = _places;
    if (cached != null) return cached;
    final places = <Place>[];
    for (final MapArea area in _areas) {
      final Uint8List? bytes = await storage.read(placesPath(area.id));
      if (bytes != null) places.addAll(Place.parseList(jsonDecode(utf8.decode(bytes))));
    }
    return _places = places;
  }

  Future<void> _saveIndex() async {
    _places = null;
    final String json = jsonEncode([for (final area in _areas) area.toJson()]);
    await storage.write(_indexPath, Uint8List.fromList(utf8.encode(json)));
    notifyListeners();
  }
}
