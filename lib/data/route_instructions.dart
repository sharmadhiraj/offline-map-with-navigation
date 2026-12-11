import 'dart:math' as math;

import 'package:offline_map_with_navigation/data/road_graph.dart';
import 'package:offline_map_with_navigation/models/maneuver.dart';
import 'package:offline_map_with_navigation/models/route_plan.dart';
import 'package:offline_map_with_navigation/models/travel_mode.dart';

/// Turns a path of graph edges into a [RoutePlan] with simple turn instructions.
class RouteInstructions {
  const RouteInstructions(this.graph);

  static const _bearingSampleMeters = 15.0;
  static const _minimumStepMeters = 20.0;

  /// Turns closer than this, as at a divided road, are told as one.
  static const _mergeMeters = 30.0;

  static const _shortStretchMeters = 200.0;
  static const _compassNames = [
    "north",
    "north-east",
    "east",
    "south-east",
    "south",
    "south-west",
    "west",
    "north-west",
  ];

  final RoadGraph graph;

  RoutePlan toPlan(List<int> edges, TravelMode mode) {
    final List<int> nodes = [graph.sourceOf(edges.first), for (final edge in edges) graph.edgeTargets[edge]];
    final distances = <double>[0];
    var duration = 0.0;
    for (final edge in edges) {
      distances.add(distances.last + graph.edgeLengths[edge]);
      duration += graph.secondsOn(edge, mode);
    }
    return RoutePlan(
      mode: mode,
      points: [for (final node in nodes) graph.pointOf(node)],
      distanceMeters: distances.last,
      durationSeconds: duration,
      maneuvers: _maneuvers(nodes, edges, distances),
    );
  }

  List<Maneuver> _maneuvers(List<int> nodes, List<int> edges, List<double> distances) {
    final double firstBearing = _bearing(nodes.first, _nodeAhead(nodes, distances, 0));
    String currentName = graph.nameOf(edges.first);
    final maneuvers = [
      Maneuver(
        type: ManeuverType.depart,
        point: graph.pointOf(nodes.first),
        distanceFromStart: 0,
        streetName: currentName,
        compassDirection: _compassNames[((firstBearing + 22.5) % 360 ~/ 45)],
      ),
    ];
    double lastIncoming = firstBearing;
    for (var index = 1; index < edges.length; index++) {
      final int node = nodes[index];
      final String nextName = graph.nameOf(edges[index]);
      if (graph.degree(node) <= 2) {
        if (currentName.isEmpty) currentName = nextName;
        continue;
      }
      final double incoming = _bearing(_nodeBehind(nodes, distances, index), node);
      final double outgoing = _bearing(node, _nodeAhead(nodes, distances, index));
      final Maneuver previous = maneuvers.last;
      final bool isMerge =
          previous.type != ManeuverType.depart && distances[index] - previous.distanceFromStart < _mergeMeters;
      final ManeuverType type = ManeuverType.fromTurnAngle(_turn(isMerge ? lastIncoming : incoming, outgoing));
      final bool isNewStreet = nextName.isNotEmpty && !_isSameStreet(nextName, currentName);
      final bool isSlight =
          type == ManeuverType.straight || type == ManeuverType.slightLeft || type == ManeuverType.slightRight;
      if (isMerge && !isNewStreet) continue;
      if (isSlight && !isNewStreet) continue;
      if (distances[index] < _minimumStepMeters || distances.last - distances[index] < _minimumStepMeters) continue;
      if (isMerge) {
        maneuvers.removeLast();
      } else {
        lastIncoming = incoming;
      }
      maneuvers.add(
        Maneuver(
          type: type,
          point: isMerge ? previous.point : graph.pointOf(node),
          distanceFromStart: isMerge ? previous.distanceFromStart : distances[index],
          streetName: nextName,
        ),
      );
      currentName = nextName;
    }
    maneuvers.add(
      Maneuver(
        type: ManeuverType.arrive,
        point: graph.pointOf(nodes.last),
        distanceFromStart: distances.last,
        streetName: "",
      ),
    );
    return _withoutNameFlicker(maneuvers);
  }

  /// OpenStreetMap names often change for a short stretch or differ in spelling ("Darbar Marg", "Durbar Marg"), so a
  /// "Continue onto" step is kept only when it names a new street that lasts.
  static bool _isSameStreet(String name, String other) => name.toLowerCase() == other.toLowerCase();

  static List<Maneuver> _withoutNameFlicker(List<Maneuver> maneuvers) {
    final kept = <Maneuver>[];
    for (var index = 0; index < maneuvers.length; index++) {
      final Maneuver step = maneuvers[index];
      if (step.type == ManeuverType.straight) {
        final Maneuver next = maneuvers[index + 1];
        final bool isShortStretch =
            next.type == ManeuverType.straight && next.distanceFromStart - step.distanceFromStart < _shortStretchMeters;
        if (isShortStretch || _isSameStreet(step.streetName, kept.last.streetName)) continue;
      }
      kept.add(step);
    }
    return kept;
  }

  int _nodeBehind(List<int> nodes, List<double> distances, int index) {
    int behind = index - 1;
    while (behind > 0 && distances[index] - distances[behind] < _bearingSampleMeters) {
      behind--;
    }
    return nodes[behind];
  }

  int _nodeAhead(List<int> nodes, List<double> distances, int index) {
    int ahead = index + 1;
    while (ahead < nodes.length - 1 && distances[ahead] - distances[index] < _bearingSampleMeters) {
      ahead++;
    }
    return nodes[ahead];
  }

  /// Degrees from -180 to 180, positive to the right.
  static double _turn(double incoming, double outgoing) => ((outgoing - incoming + 540) % 360) - 180;

  /// Compass bearing in degrees, clockwise from north.
  double _bearing(int from, int to) {
    final double dx = (graph.nodeX[to] - graph.nodeX[from]).toDouble();
    final double dy = (graph.nodeY[to] - graph.nodeY[from]).toDouble();
    return (math.atan2(dx, -dy) * 180 / math.pi + 360) % 360;
  }
}
