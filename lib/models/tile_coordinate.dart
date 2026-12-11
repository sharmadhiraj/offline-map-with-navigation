import 'dart:math' as math;

import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

class TileCoordinate {
  const TileCoordinate(this.z, this.x, this.y);

  static const maxZoom = 14;
  static const extent = 4096;
  static const worldSize = (1 << maxZoom) * extent;

  final int z;
  final int x;
  final int y;

  String get path => "$z/$x/$y";

  bool get isRoutingZoom => z == maxZoom;

  static int tileX(double longitude, int zoom) {
    final int tileCount = 1 << zoom;
    return ((longitude + 180) / 360 * tileCount).floor().clamp(0, tileCount - 1);
  }

  static int tileY(double latitude, int zoom) {
    final int tileCount = 1 << zoom;
    final double radians = latitude.clamp(-85.0511, 85.0511) * math.pi / 180;
    final double mercatorY = math.log(math.tan(radians) + 1 / math.cos(radians));
    return ((1 - mercatorY / math.pi) / 2 * tileCount).floor().clamp(0, tileCount - 1);
  }

  static TileRange rangeAt(LatLngBounds bounds, int zoom) {
    return TileRange(
      zoom: zoom,
      minX: tileX(bounds.west, zoom),
      maxX: tileX(bounds.east, zoom),
      minY: tileY(bounds.north, zoom),
      maxY: tileY(bounds.south, zoom),
    );
  }

  static List<TileCoordinate> covering(LatLngBounds bounds) {
    return [for (var zoom = 0; zoom <= maxZoom; zoom++) ...rangeAt(bounds, zoom).tiles];
  }

  static int countCovering(LatLngBounds bounds) {
    var count = 0;
    for (var zoom = 0; zoom <= maxZoom; zoom++) {
      count += rangeAt(bounds, zoom).length;
    }
    return count;
  }

  @override
  bool operator ==(Object other) => other is TileCoordinate && other.z == z && other.x == x && other.y == y;

  @override
  int get hashCode => Object.hash(z, x, y);

  @override
  String toString() => path;
}

class TileRange {
  const TileRange({required this.zoom, required this.minX, required this.maxX, required this.minY, required this.maxY});

  final int zoom;
  final int minX;
  final int maxX;
  final int minY;
  final int maxY;

  int get length => (maxX - minX + 1) * (maxY - minY + 1);

  bool contains(int z, int x, int y) => z == zoom && x >= minX && x <= maxX && y >= minY && y <= maxY;

  Iterable<TileCoordinate> get tiles sync* {
    for (int x = minX; x <= maxX; x++) {
      for (int y = minY; y <= maxY; y++) {
        yield TileCoordinate(zoom, x, y);
      }
    }
  }
}

class WorldPoint {
  const WorldPoint(this.x, this.y);

  factory WorldPoint.fromLatLng(LatLng point) {
    final double radians = point.latitude.clamp(-85.0511, 85.0511) * math.pi / 180;
    final double mercatorY = math.log(math.tan(radians) + 1 / math.cos(radians));
    return WorldPoint(
      ((point.longitude + 180) / 360 * TileCoordinate.worldSize).round(),
      ((1 - mercatorY / math.pi) / 2 * TileCoordinate.worldSize).round(),
    );
  }

  final int x;
  final int y;

  static LatLng toLatLng(int x, int y) {
    const int size = TileCoordinate.worldSize;
    final double longitude = x / size * 360 - 180;
    final double mercatorY = math.pi * (1 - 2 * y / size);
    final double latitude = math.atan((math.exp(mercatorY) - math.exp(-mercatorY)) / 2) * 180 / math.pi;
    return LatLng(latitude, longitude);
  }

  LatLng get latLng => toLatLng(x, y);
}
