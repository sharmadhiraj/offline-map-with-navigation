import 'dart:typed_data';

import 'package:fixnum/fixnum.dart';
import 'package:latlong2/latlong.dart';
import 'package:offline_map_with_navigation/models/place.dart';
import 'package:offline_map_with_navigation/models/road_line.dart';
import 'package:offline_map_with_navigation/models/tile_coordinate.dart';
import 'package:vector_tile/vector_tile.dart';

/// Roads and named places read from zoom 14 OpenMapTiles vector tiles.
class TileFeatures {
  TileFeatures();

  final List<RoadLine> roads = [];
  final List<Place> places = [];

  static Future<TileFeatures> extractAll(List<(TileCoordinate, Uint8List)> tiles) async {
    final features = TileFeatures();
    for (final (coordinate, bytes) in tiles) {
      await features.addTile(coordinate, bytes);
    }
    return features;
  }

  Future<void> addTile(TileCoordinate coordinate, Uint8List bytes) async {
    final VectorTile tile = VectorTile.fromBytes(bytes: bytes);
    final Map<String, VectorTileLayer> layers = {for (final layer in tile.layers) layer.name: layer};
    final Map<int, String> streetNames = _streetNamesByPoint(layers["transportation_name"]);
    _addRoads(coordinate, layers["transportation"], streetNames);
    _addPlaces(coordinate, layers["place"], (properties) => _text(properties, "class"));
    _addPlaces(coordinate, layers["poi"], (properties) => _text(properties, "subclass") ?? _text(properties, "class"));
    _addPlaces(coordinate, layers["aerodrome_label"], (_) => "airport");
    _addStreets(coordinate, layers["transportation_name"]);
  }

  void _addRoads(TileCoordinate coordinate, VectorTileLayer? layer, Map<int, String> streetNames) {
    if (layer == null) return;
    for (final VectorTileFeature feature in layer.features) {
      final Map<String, VectorTileValue> properties = feature.decodeProperties();
      final RoadClass? roadClass = RoadClass.fromTile(_text(properties, "class"), _text(properties, "subclass"));
      if (roadClass == null) continue;
      final int flags = _roadFlags(properties);
      for (final List<List<double>> line in _lines(feature.decodeGeometry())) {
        for (final List<(int, int)> part in _clipToTile(line)) {
          final points = Int32List(part.length * 2);
          final nameCounts = <String, int>{};
          for (var index = 0; index < part.length; index++) {
            final (int x, int y) = part[index];
            points[index * 2] = coordinate.x * TileCoordinate.extent + x;
            points[index * 2 + 1] = coordinate.y * TileCoordinate.extent + y;
            final String? name = streetNames[_pointKey(x, y)];
            if (name != null) nameCounts[name] = (nameCounts[name] ?? 0) + 1;
          }
          final MapEntry<String, int>? name = nameCounts.entries.fold<MapEntry<String, int>?>(
            null,
            (best, entry) => best == null || entry.value > best.value ? entry : best,
          );
          roads.add(RoadLine(roadClass: roadClass, flags: flags, name: name?.key ?? "", points: points));
        }
      }
    }
  }

  Map<int, String> _streetNamesByPoint(VectorTileLayer? layer) {
    final names = <int, String>{};
    if (layer == null) return names;
    for (final VectorTileFeature feature in layer.features) {
      final String? name = _name(feature.decodeProperties());
      if (name == null) continue;
      for (final List<List<double>> line in _lines(feature.decodeGeometry())) {
        for (final point in line) {
          names[_pointKey(point[0].round(), point[1].round())] = name;
        }
      }
    }
    return names;
  }

  void _addPlaces(
    TileCoordinate coordinate,
    VectorTileLayer? layer,
    String? Function(Map<String, VectorTileValue>) category,
  ) {
    if (layer == null) return;
    for (final VectorTileFeature feature in layer.features) {
      final Map<String, VectorTileValue> properties = feature.decodeProperties();
      final String? name = _name(properties);
      final Geometry? geometry = feature.decodeGeometry();
      if (name == null || geometry is! GeometryPoint) continue;
      _addPlace(coordinate, name, category(properties) ?? "", geometry.coordinates);
    }
  }

  void _addStreets(TileCoordinate coordinate, VectorTileLayer? layer) {
    if (layer == null) return;
    final seen = <String>{};
    for (final VectorTileFeature feature in layer.features) {
      final String? name = _name(feature.decodeProperties());
      if (name == null || !seen.add(name)) continue;
      final List<List<double>>? line = _lines(feature.decodeGeometry()).firstOrNull;
      if (line == null || line.isEmpty) continue;
      _addPlace(coordinate, name, "street", line[line.length ~/ 2]);
    }
  }

  void _addPlace(TileCoordinate coordinate, String name, String category, List<double> point) {
    final (double x, double y) = (point[0], point[1]);
    if (x < 0 || y < 0 || x >= TileCoordinate.extent || y >= TileCoordinate.extent) return;
    final LatLng world = WorldPoint.toLatLng(
      coordinate.x * TileCoordinate.extent + x.round(),
      coordinate.y * TileCoordinate.extent + y.round(),
    );
    places.add(Place(name: name, category: category, point: world));
  }

  static int _pointKey(int x, int y) => (x + 1024) * 8192 + (y + 1024);

  static List<List<List<double>>> _lines(Geometry? geometry) {
    return switch (geometry) {
      GeometryLineString(:final coordinates) => [coordinates],
      GeometryMultiLineString(:final coordinates) => coordinates,
      _ => const [],
    };
  }

  /// Clips a line to the tile square so neighbouring tiles meet on the same edge.
  static List<List<(int, int)>> _clipToTile(List<List<double>> line) {
    const double size = TileCoordinate.extent * 1.0;
    final parts = <List<(int, int)>>[];
    var current = <(int, int)>[];
    for (var index = 0; index < line.length - 1; index++) {
      final ((int, int), (int, int))? clipped = _clipSegment(line[index], line[index + 1], size);
      if (clipped == null) {
        if (current.length > 1) parts.add(current);
        current = [];
        continue;
      }
      final ((int, int) start, (int, int) end) = clipped;
      if (current.isEmpty || current.last != start) {
        if (current.length > 1) parts.add(current);
        current = [start];
      }
      if (end != current.last) current.add(end);
    }
    if (current.length > 1) parts.add(current);
    return parts;
  }

  static ((int, int), (int, int))? _clipSegment(List<double> from, List<double> to, double size) {
    final double dx = to[0] - from[0];
    final double dy = to[1] - from[1];
    var enter = 0.0;
    var exit = 1.0;
    for (final (p, q) in [(-dx, from[0]), (dx, size - from[0]), (-dy, from[1]), (dy, size - from[1])]) {
      if (p == 0) {
        if (q < 0) return null;
        continue;
      }
      final double ratio = q / p;
      if (p < 0) {
        if (ratio > exit) return null;
        if (ratio > enter) enter = ratio;
      } else {
        if (ratio < enter) return null;
        if (ratio < exit) exit = ratio;
      }
    }
    (int, int) pointAt(double ratio) => ((from[0] + dx * ratio).round(), (from[1] + dy * ratio).round());
    return (pointAt(enter), pointAt(exit));
  }

  static int _roadFlags(Map<String, VectorTileValue> properties) {
    var flags = 0;
    final int? oneWay = _number(properties, "oneway");
    if (oneWay == 1) flags |= RoadFlags.oneWay;
    if (oneWay == -1) flags |= RoadFlags.oneWayReversed;
    if (_text(properties, "access") == "no") flags |= RoadFlags.noAccess;
    final String? brunnel = _text(properties, "brunnel");
    final int layer = _number(properties, "layer") ?? 0;
    if (brunnel == "bridge" || brunnel == "tunnel" || layer != 0) flags |= RoadFlags.bridgeOrTunnel;
    if (_number(properties, "ramp") == 1) flags |= RoadFlags.ramp;
    flags |= switch (_text(properties, "bicycle")) {
      "yes" || "designated" || "permissive" => RoadFlags.bicycleAllowed,
      "no" || "private" => RoadFlags.bicycleForbidden,
      _ => 0,
    };
    flags |= switch (_text(properties, "foot")) {
      "yes" || "designated" || "permissive" => RoadFlags.footAllowed,
      "no" || "private" => RoadFlags.footForbidden,
      _ => 0,
    };
    return flags;
  }

  static String? _name(Map<String, VectorTileValue> properties) {
    final String? name = _text(properties, "name:latin") ?? _text(properties, "name");
    return name == null || name.trim().isEmpty ? null : name.trim();
  }

  static String? _text(Map<String, VectorTileValue> properties, String key) {
    final Object? value = properties[key]?.value;
    return value is String ? value : null;
  }

  static int? _number(Map<String, VectorTileValue> properties, String key) {
    return switch (properties[key]?.value) {
      final Int64 value => value.toInt(),
      final num value => value.toInt(),
      _ => null,
    };
  }
}
