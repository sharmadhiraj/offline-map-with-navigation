import 'dart:math' as math;
import 'dart:typed_data';

import 'package:collection/collection.dart';
import 'package:latlong2/latlong.dart';
import 'package:offline_map_with_navigation/models/road_line.dart';
import 'package:offline_map_with_navigation/models/tile_coordinate.dart';
import 'package:offline_map_with_navigation/models/travel_mode.dart';

/// Directed road graph in compressed sparse row form, built from [RoadLine]s.
class RoadGraph {
  const RoadGraph({
    required this.nodeX,
    required this.nodeY,
    required this.edgeOffsets,
    required this.edgeTargets,
    required this.edgeLengths,
    required this.edgeClasses,
    required this.edgeFlags,
    required this.edgeNames,
    required this.names,
    required this.isConnected,
  });

  factory RoadGraph.build(List<RoadLine> lines) => _RoadGraphBuilder(lines).build();

  static const _earthCircumference = 40075016.686;
  static const _maxSnapMeters = 500.0;

  final Int32List nodeX;
  final Int32List nodeY;
  final Int32List edgeOffsets;
  final Int32List edgeTargets;
  final Float32List edgeLengths;
  final Uint8List edgeClasses;
  final Uint16List edgeFlags;
  final Int32List edgeNames;
  final List<String> names;

  /// 1 for nodes in a large connected part of the network, so routes never start on an isolated stub.
  final Uint8List isConnected;

  int get nodeCount => nodeX.length;

  int get edgeCount => edgeTargets.length;

  int degree(int node) => edgeOffsets[node + 1] - edgeOffsets[node];

  LatLng pointOf(int node) => WorldPoint.toLatLng(nodeX[node], nodeY[node]);

  String nameOf(int edge) => names[edgeNames[edge]];

  bool allows(int edge, TravelMode mode) => mode.allows(RoadClass.values[edgeClasses[edge]], edgeFlags[edge]);

  double secondsOn(int edge, TravelMode mode) {
    final double speed = mode.speedOn(RoadClass.values[edgeClasses[edge]], edgeFlags[edge]) ?? 1;
    return edgeLengths[edge] / (speed / 3.6);
  }

  double metersBetween(int fromX, int fromY, int toX, int toY) {
    final double dx = (toX - fromX).toDouble();
    final double dy = (toY - fromY).toDouble();
    return math.sqrt(dx * dx + dy * dy) * metersPerUnit((fromY + toY) ~/ 2);
  }

  static double metersPerUnit(int worldY) {
    final double latitude = WorldPoint.toLatLng(0, worldY).latitude;
    return _earthCircumference * math.cos(latitude * math.pi / 180) / TileCoordinate.worldSize;
  }

  /// The closest node with a road this mode may use, or null when none is near.
  int? nearestNode(LatLng point, TravelMode mode) {
    final target = WorldPoint.fromLatLng(point);
    int? best;
    double bestDistance = double.infinity;
    for (var node = 0; node < nodeCount; node++) {
      final double dx = (nodeX[node] - target.x).toDouble();
      final double dy = (nodeY[node] - target.y).toDouble();
      final double distance = dx * dx + dy * dy;
      if (distance >= bestDistance || isConnected[node] == 0 || !_hasUsableEdge(node, mode)) continue;
      best = node;
      bestDistance = distance;
    }
    if (best == null) return null;
    final double meters = metersBetween(nodeX[best], nodeY[best], target.x, target.y);
    return meters <= _maxSnapMeters ? best : null;
  }

  bool _hasUsableEdge(int node, TravelMode mode) {
    for (int edge = edgeOffsets[node]; edge < edgeOffsets[node + 1]; edge++) {
      if (allows(edge, mode)) return true;
    }
    return false;
  }

  /// A* search by travel time. Returns the edges of the fastest path, or null.
  List<int>? findPath(int from, int to, TravelMode mode) {
    final bestSeconds = Float64List(nodeCount)..fillRange(0, nodeCount, double.infinity);
    final arrivedBy = Int32List(nodeCount)..fillRange(0, nodeCount, -1);
    final double maxSpeed = mode.maxSpeedKmh / 3.6;
    double estimate(int node) => metersBetween(nodeX[node], nodeY[node], nodeX[to], nodeY[to]) / maxSpeed;
    final queue = PriorityQueue<(double, int)>((a, b) => a.$1.compareTo(b.$1))..add((estimate(from), from));
    bestSeconds[from] = 0;
    while (queue.isNotEmpty) {
      final (double priority, int node) = queue.removeFirst();
      if (node == to) return _edgesTo(to, from, arrivedBy);
      if (priority - estimate(node) > bestSeconds[node] + 1e-6) continue;
      for (int edge = edgeOffsets[node]; edge < edgeOffsets[node + 1]; edge++) {
        if (!allows(edge, mode)) continue;
        final int next = edgeTargets[edge];
        final double seconds = bestSeconds[node] + secondsOn(edge, mode);
        if (seconds >= bestSeconds[next]) continue;
        bestSeconds[next] = seconds;
        arrivedBy[next] = edge;
        queue.add((seconds + estimate(next), next));
      }
    }
    return null;
  }

  List<int> _edgesTo(int to, int from, Int32List arrivedBy) {
    final edges = <int>[];
    var node = to;
    while (node != from) {
      final int edge = arrivedBy[node];
      edges.add(edge);
      node = sourceOf(edge);
    }
    return edges.reversed.toList();
  }

  int sourceOf(int edge) {
    var low = 0;
    int high = nodeCount - 1;
    while (low < high) {
      final int middle = (low + high + 1) ~/ 2;
      if (edgeOffsets[middle] <= edge) {
        low = middle;
      } else {
        high = middle - 1;
      }
    }
    return low;
  }
}

class _RoadGraphBuilder {
  _RoadGraphBuilder(this.lines);

  static const _cellSize = 512;
  static const _boundarySnap = 3;

  final List<RoadLine> lines;
  final Map<(int, int, bool), int> _boundaryPoints = {};

  RoadGraph build() {
    final List<Int32List> points = [for (final line in lines) _snapBoundaries(line.points)];
    final Map<(int, int), List<(double, int, int)>> inserts = _crossingInserts(points);
    final nodeIds = <int, int>{};
    final nodeX = <int>[];
    final nodeY = <int>[];
    final names = <String, int>{};
    final edges = <_Edge>[];
    final segments = <(int, int)>{};

    int nodeFor(int x, int y) {
      return nodeIds.putIfAbsent(x * TileCoordinate.worldSize + y, () {
        nodeX.add(x);
        nodeY.add(y);
        return nodeX.length - 1;
      });
    }

    for (var lineIndex = 0; lineIndex < lines.length; lineIndex++) {
      final RoadLine line = lines[lineIndex];
      final Int32List linePoints = points[lineIndex];
      final int nameId = names.putIfAbsent(line.name, () => names.length);
      final sequence = <int>[];
      for (var index = 0; index < linePoints.length ~/ 2; index++) {
        sequence.add(nodeFor(linePoints[index * 2], linePoints[index * 2 + 1]));
        final List<(double, int, int)>? segmentInserts = inserts[(lineIndex, index)];
        if (segmentInserts == null) continue;
        segmentInserts.sort((a, b) => a.$1.compareTo(b.$1));
        for (final (_, x, y) in segmentInserts) {
          sequence.add(nodeFor(x, y));
        }
      }
      for (var index = 0; index < sequence.length - 1; index++) {
        final (int from, int to) = (sequence[index], sequence[index + 1]);
        if (from == to || !segments.add(from < to ? (from, to) : (to, from))) continue;
        final double dx = (nodeX[to] - nodeX[from]).toDouble();
        final double dy = (nodeY[to] - nodeY[from]).toDouble();
        final double length = math.sqrt(dx * dx + dy * dy) * RoadGraph.metersPerUnit(nodeY[from]);
        edges
          ..add(_Edge(from, to, length, line.roadClass.index, line.flags, nameId))
          ..add(_Edge(to, from, length, line.roadClass.index, line.flags | RoadFlags.againstLineDirection, nameId));
      }
    }
    return _toGraph(nodeX, nodeY, edges, names.keys.toList());
  }

  /// Joins points that sit on the same tile edge but were rounded apart by tile clipping.
  Int32List _snapBoundaries(Int32List points) {
    final snapped = Int32List.fromList(points);
    for (var index = 0; index < snapped.length; index += 2) {
      final int x = snapped[index];
      final int y = snapped[index + 1];
      if (x % TileCoordinate.extent == 0) snapped[index + 1] = _snapAlongEdge(x, y, isVertical: true);
      if (y % TileCoordinate.extent == 0) snapped[index] = _snapAlongEdge(y, x, isVertical: false);
    }
    return snapped;
  }

  int _snapAlongEdge(int edgePosition, int position, {required bool isVertical}) {
    (int, int, bool) keyOf(int bucket) => (edgePosition, bucket, isVertical);
    final int bucket = position ~/ _boundarySnap;
    for (int neighbour = bucket - 1; neighbour <= bucket + 1; neighbour++) {
      final int? existing = _boundaryPoints[keyOf(neighbour)];
      if (existing != null && (existing - position).abs() <= _boundarySnap) return existing;
    }
    _boundaryPoints[keyOf(bucket)] = position;
    return position;
  }

  /// Junction points where ground level roads cross or touch without a shared vertex.
  Map<(int, int), List<(double, int, int)>> _crossingInserts(List<Int32List> points) {
    final cells = <int, List<(int, int)>>{};
    for (var lineIndex = 0; lineIndex < lines.length; lineIndex++) {
      final Int32List linePoints = points[lineIndex];
      for (var index = 0; index < linePoints.length ~/ 2 - 1; index++) {
        final int minX = math.min(linePoints[index * 2], linePoints[index * 2 + 2]) ~/ _cellSize;
        final int maxX = math.max(linePoints[index * 2], linePoints[index * 2 + 2]) ~/ _cellSize;
        final int minY = math.min(linePoints[index * 2 + 1], linePoints[index * 2 + 3]) ~/ _cellSize;
        final int maxY = math.max(linePoints[index * 2 + 1], linePoints[index * 2 + 3]) ~/ _cellSize;
        for (var cellX = minX; cellX <= maxX; cellX++) {
          for (var cellY = minY; cellY <= maxY; cellY++) {
            cells.putIfAbsent(cellX * 1000000 + cellY, () => []).add((lineIndex, index));
          }
        }
      }
    }
    final inserts = <(int, int), List<(double, int, int)>>{};
    for (final MapEntry(key: cell, value: segments) in cells.entries) {
      for (var first = 0; first < segments.length; first++) {
        for (int second = first + 1; second < segments.length; second++) {
          final (int, int) a = segments[first];
          final (int, int) b = segments[second];
          if (a.$1 == b.$1 && (a.$2 - b.$2).abs() <= 1) continue;
          final (double, double, int, int)? crossing = _crossing(points[a.$1], a.$2, points[b.$1], b.$2);
          if (crossing == null) continue;
          final (double ratioA, double ratioB, int x, int y) = crossing;
          if ((x ~/ _cellSize) * 1000000 + (y ~/ _cellSize) != cell) continue;
          if (!_canJoin(a.$1, points[a.$1], x, y) || !_canJoin(b.$1, points[b.$1], x, y)) continue;
          _addInsert(inserts, a, ratioA, x, y, points[a.$1]);
          _addInsert(inserts, b, ratioB, x, y, points[b.$1]);
        }
      }
    }
    return inserts;
  }

  /// Bridges and tunnels only join other roads at their own ends.
  bool _canJoin(int lineIndex, Int32List linePoints, int x, int y) {
    if (!lines[lineIndex].hasFlag(RoadFlags.bridgeOrTunnel)) return true;
    bool isNear(int index) => (linePoints[index] - x).abs() <= 2 && (linePoints[index + 1] - y).abs() <= 2;
    return isNear(0) || isNear(linePoints.length - 2);
  }

  void _addInsert(
    Map<(int, int), List<(double, int, int)>> inserts,
    (int, int) segment,
    double ratio,
    int x,
    int y,
    Int32List linePoints,
  ) {
    final int index = segment.$2;
    final bool isStart = linePoints[index * 2] == x && linePoints[index * 2 + 1] == y;
    final bool isEnd = linePoints[index * 2 + 2] == x && linePoints[index * 2 + 3] == y;
    if (isStart || isEnd) return;
    inserts.putIfAbsent(segment, () => []).add((ratio, x, y));
  }

  static (double, double, int, int)? _crossing(Int32List first, int firstIndex, Int32List second, int secondIndex) {
    final double px = first[firstIndex * 2].toDouble();
    final double py = first[firstIndex * 2 + 1].toDouble();
    final double rx = first[firstIndex * 2 + 2] - px;
    final double ry = first[firstIndex * 2 + 3] - py;
    final double qx = second[secondIndex * 2].toDouble();
    final double qy = second[secondIndex * 2 + 1].toDouble();
    final double sx = second[secondIndex * 2 + 2] - qx;
    final double sy = second[secondIndex * 2 + 3] - qy;
    final double denominator = rx * sy - ry * sx;
    if (denominator.abs() < 1e-9) return null;
    final double t = ((qx - px) * sy - (qy - py) * sx) / denominator;
    final double u = ((qx - px) * ry - (qy - py) * rx) / denominator;
    final double toleranceT = 1.5 / math.sqrt(rx * rx + ry * ry);
    final double toleranceU = 1.5 / math.sqrt(sx * sx + sy * sy);
    if (t < -toleranceT || t > 1 + toleranceT || u < -toleranceU || u > 1 + toleranceU) return null;
    final double ratio = t.clamp(0.0, 1.0);
    return (ratio, u.clamp(0.0, 1.0), (px + rx * ratio).round(), (py + ry * ratio).round());
  }

  static RoadGraph _toGraph(List<int> nodeX, List<int> nodeY, List<_Edge> edges, List<String> names) {
    final int nodeCount = nodeX.length;
    final offsets = Int32List(nodeCount + 1);
    for (final edge in edges) {
      offsets[edge.from + 1]++;
    }
    for (var node = 0; node < nodeCount; node++) {
      offsets[node + 1] += offsets[node];
    }
    final fill = Int32List.fromList(offsets);
    final targets = Int32List(edges.length);
    final lengths = Float32List(edges.length);
    final classes = Uint8List(edges.length);
    final flags = Uint16List(edges.length);
    final nameIds = Int32List(edges.length);
    for (final edge in edges) {
      final int slot = fill[edge.from]++;
      targets[slot] = edge.to;
      lengths[slot] = edge.length;
      classes[slot] = edge.roadClass;
      flags[slot] = edge.flags;
      nameIds[slot] = edge.name;
    }
    return RoadGraph(
      isConnected: _connectedNodes(nodeCount, offsets, targets),
      nodeX: Int32List.fromList(nodeX),
      nodeY: Int32List.fromList(nodeY),
      edgeOffsets: offsets,
      edgeTargets: targets,
      edgeLengths: lengths,
      edgeClasses: classes,
      edgeFlags: flags,
      edgeNames: nameIds,
      names: names,
    );
  }
}

Uint8List _connectedNodes(int nodeCount, Int32List offsets, Int32List targets) {
  const minimumSize = 100;
  final component = Int32List(nodeCount)..fillRange(0, nodeCount, -1);
  final sizes = <int>[];
  for (var start = 0; start < nodeCount; start++) {
    if (component[start] >= 0) continue;
    final int id = sizes.length;
    var size = 0;
    final stack = [start];
    component[start] = id;
    while (stack.isNotEmpty) {
      final int node = stack.removeLast();
      size++;
      for (int edge = offsets[node]; edge < offsets[node + 1]; edge++) {
        final int next = targets[edge];
        if (component[next] >= 0) continue;
        component[next] = id;
        stack.add(next);
      }
    }
    sizes.add(size);
  }
  final int threshold = math.min(minimumSize, sizes.fold(0, math.max));
  final connected = Uint8List(nodeCount);
  for (var node = 0; node < nodeCount; node++) {
    if (sizes[component[node]] >= threshold) connected[node] = 1;
  }
  return connected;
}

class _Edge {
  const _Edge(this.from, this.to, this.length, this.roadClass, this.flags, this.name);

  final int from;
  final int to;
  final double length;
  final int roadClass;
  final int flags;
  final int name;
}
