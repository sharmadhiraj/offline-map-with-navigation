import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:offline_map_with_navigation/models/tile_coordinate.dart';

class MapArea {
  const MapArea({
    required this.id,
    required this.name,
    required this.south,
    required this.west,
    required this.north,
    required this.east,
    required this.downloadedAt,
    required this.tileCount,
    required this.sizeInBytes,
  });

  factory MapArea.fromJson(Map<String, dynamic> json) {
    return MapArea(
      id: json["id"] as String,
      name: json["name"] as String,
      south: (json["south"] as num).toDouble(),
      west: (json["west"] as num).toDouble(),
      north: (json["north"] as num).toDouble(),
      east: (json["east"] as num).toDouble(),
      downloadedAt: DateTime.parse(json["downloadedAt"] as String),
      tileCount: json["tileCount"] as int,
      sizeInBytes: json["sizeInBytes"] as int,
    );
  }

  final String id;
  final String name;
  final double south;
  final double west;
  final double north;
  final double east;
  final DateTime downloadedAt;
  final int tileCount;
  final int sizeInBytes;

  LatLngBounds get bounds => LatLngBounds(LatLng(south, west), LatLng(north, east));

  String get folder => "areas/$id";

  bool contains(LatLng point) => bounds.contains(point);

  bool hasTile(int z, int x, int y) =>
      z <= TileCoordinate.maxZoom && TileCoordinate.rangeAt(bounds, z).contains(z, x, y);

  static List<MapArea> parseList(dynamic list) {
    if (list is! List) return [];
    return list.whereType<Map<String, dynamic>>().map(MapArea.fromJson).toList();
  }

  Map<String, dynamic> toJson() {
    return {
      "id": id,
      "name": name,
      "south": south,
      "west": west,
      "north": north,
      "east": east,
      "downloadedAt": downloadedAt.toIso8601String(),
      "tileCount": tileCount,
      "sizeInBytes": sizeInBytes,
    };
  }
}
