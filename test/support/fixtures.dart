import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:offline_map_with_navigation/data/open_free_map.dart';
import 'package:offline_map_with_navigation/models/tile_coordinate.dart';

/// Real zoom 14 tiles around Banepa, Nepal: an L of three tiles sharing two edges.
const fixtureTiles = [
  TileCoordinate(14, 12084, 6883),
  TileCoordinate(14, 12085, 6882),
  TileCoordinate(14, 12085, 6883),
];

Uint8List readFixtureTile(TileCoordinate tile) {
  return File("test/fixtures/tiles/${tile.z}_${tile.x}_${tile.y}.pbf").readAsBytesSync();
}

List<(TileCoordinate, Uint8List)> fixtureTileBytes() => [
  for (final tile in fixtureTiles) (tile, readFixtureTile(tile)),
];

/// Inside tile 14/12085/6882 (north) and 14/12085/6883 (south).
const northPoint = LatLng(27.6380, 85.5500);
const southPoint = LatLng(27.6150, 85.5520);

/// A small box inside the fixture tiles, covering one zoom 14 tile row.
final fixtureBounds = LatLngBounds(const LatLng(27.6200, 85.5420), const LatLng(27.6400, 85.5560));

/// OpenFreeMap stand-in: fixture tiles at zoom 14, a tiny tile elsewhere, counting requests.
class FakeOpenFreeMap {
  FakeOpenFreeMap({this.otherTileBytes = 100});

  final int otherTileBytes;
  final List<Uri> requests = [];

  OpenFreeMap get client => OpenFreeMap(client: MockClient(_handle));

  Future<http.Response> _handle(http.Request request) async {
    requests.add(request.url);
    if (request.url.path == "/planet") {
      return http.Response('{"tiles":["https://tiles.example/planet/v1/{z}/{x}/{y}.pbf"]}', 200);
    }
    final List<String> parts = request.url.pathSegments;
    final int z = int.parse(parts[parts.length - 3]);
    final int x = int.parse(parts[parts.length - 2]);
    final int y = int.parse(parts.last.replaceAll(".pbf", ""));
    final tile = TileCoordinate(z, x, y);
    if (fixtureTiles.contains(tile)) return http.Response.bytes(readFixtureTile(tile), 200);
    return http.Response.bytes(Uint8List(otherTileBytes), 200);
  }
}
