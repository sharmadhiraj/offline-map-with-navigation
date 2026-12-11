import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';
import 'package:offline_map_with_navigation/data/area_repository.dart';
import 'package:offline_map_with_navigation/data/road_graph.dart';
import 'package:offline_map_with_navigation/data/route_instructions.dart';
import 'package:offline_map_with_navigation/models/road_line.dart';
import 'package:offline_map_with_navigation/models/route_plan.dart';
import 'package:offline_map_with_navigation/models/travel_mode.dart';

/// Plans routes on the device over the roads of every downloaded area.
class RoutePlanner {
  RoutePlanner(this.repository) {
    repository.addListener(() => _graph = null);
  }

  final AreaRepository repository;
  Future<RoadGraph>? _graph;

  Future<RoadGraph> _loadGraph() async {
    final List<RoadLine> lines = await repository.roadLines();
    return compute(RoadGraph.build, lines);
  }

  Future<RoutePlan> plan({required LatLng from, required LatLng to, required TravelMode mode}) async {
    if (repository.areaAt(from) == null) {
      throw const RoutePlanningException("The start is outside your downloaded areas.");
    }
    if (repository.areaAt(to) == null) {
      throw const RoutePlanningException("The destination is outside your downloaded areas.");
    }
    final RoadGraph graph = await (_graph ??= _loadGraph());
    final (RoutePlan? plan, String? error) = await compute(_planRoute, (graph, from, to, mode));
    if (plan == null) throw RoutePlanningException(error ?? "No route found.");
    return plan;
  }
}

(RoutePlan?, String?) _planRoute((RoadGraph, LatLng, LatLng, TravelMode) request) {
  final (graph, from, to, mode) = request;
  final int? start = graph.nearestNode(from, mode);
  if (start == null) return (null, "No ${mode.label.toLowerCase()} road near the start.");
  final int? end = graph.nearestNode(to, mode);
  if (end == null) return (null, "No ${mode.label.toLowerCase()} road near the destination.");
  if (start == end) return (null, "You are already there.");
  final List<int>? edges = graph.findPath(start, end, mode);
  if (edges == null) return (null, "No ${mode.label.toLowerCase()} route found inside your downloaded areas.");
  return (RouteInstructions(graph).toPlan(edges, mode), null);
}
