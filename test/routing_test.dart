import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:offline_map_with_navigation/data/road_graph.dart';
import 'package:offline_map_with_navigation/data/route_follower.dart';
import 'package:offline_map_with_navigation/data/route_instructions.dart';
import 'package:offline_map_with_navigation/data/tile_features.dart';
import 'package:offline_map_with_navigation/models/maneuver.dart';
import 'package:offline_map_with_navigation/models/road_line.dart';
import 'package:offline_map_with_navigation/models/route_plan.dart';
import 'package:offline_map_with_navigation/models/tile_coordinate.dart';
import 'package:offline_map_with_navigation/models/travel_mode.dart';

import 'support/fixtures.dart';

/// World coordinates near Banepa, so meters per unit match the real fixtures.
const _originX = 12085 * 4096;
const _originY = 6882 * 4096;

RoadLine _road(List<(int, int)> points, {String name = "", RoadClass roadClass = RoadClass.minor, int flags = 0}) {
  return RoadLine(
    roadClass: roadClass,
    flags: flags,
    name: name,
    points: Int32List.fromList([
      for (final (x, y) in points) ...[_originX + x, _originY + y],
    ]),
  );
}

LatLng _at(int x, int y) => WorldPoint.toLatLng(_originX + x, _originY + y);

RoutePlan? _route(RoadGraph graph, LatLng from, LatLng to, TravelMode mode) {
  final List<int>? edges = graph.findPath(graph.nearestNode(from, mode)!, graph.nearestNode(to, mode)!, mode);
  return edges == null ? null : RouteInstructions(graph).toPlan(edges, mode);
}

/// A street grid big enough to count as the connected network.
List<RoadLine> _grid() {
  return [
    for (var row = 0; row <= 10; row++) _road([(0, row * 200), (2000, row * 200)], name: "Row $row"),
    for (var column = 0; column <= 10; column++)
      _road([(column * 200, 0), (column * 200, 2000)], name: "Column $column"),
  ];
}

void main() {
  group("TileFeatures", () {
    late TileFeatures features;

    setUpAll(() async => features = await TileFeatures.extractAll(fixtureTileBytes()));

    test("reads roads with classes and street names", () {
      expect(features.roads.length, greaterThan(100));
      expect(features.roads.map((road) => road.roadClass).toSet(), containsAll([RoadClass.minor, RoadClass.footway]));
      expect(features.roads.where((road) => road.name.isNotEmpty), isNotEmpty);
    });

    test("clips every road to its own tile", () {
      for (final RoadLine road in features.roads) {
        final tileXs = <int>{};
        for (var index = 0; index < road.points.length; index += 2) {
          final int x = road.points[index];
          tileXs.add(x % 4096 == 0 ? -1 : x ~/ 4096);
        }
        expect(tileXs.where((tile) => tile >= 0).length, lessThanOrEqualTo(1));
      }
    });

    test("reads named places and streets inside the tiles", () {
      expect(features.places.length, greaterThan(50));
      expect(features.places.where((place) => place.category == "street"), isNotEmpty);
      expect(features.places.map((place) => place.name), contains("Kathmandu University"));
    });
  });

  group("RoadGraph on real tiles", () {
    late RoadGraph graph;

    setUpAll(() async => graph = RoadGraph.build((await TileFeatures.extractAll(fixtureTileBytes())).roads));

    test("joins roads across tile edges", () {
      for (final TravelMode mode in TravelMode.values) {
        final RoutePlan? plan = _route(graph, northPoint, southPoint, mode);
        expect(plan, isNotNull, reason: "$mode should cross from one tile into the next");
        expect(plan!.distanceMeters, greaterThan(2400));
        expect(plan.distanceMeters, lessThan(8000));
      }
    });

    test("gives turn instructions that start and arrive", () {
      final RoutePlan plan = _route(graph, northPoint, southPoint, TravelMode.car)!;
      expect(plan.maneuvers.first.type, ManeuverType.depart);
      expect(plan.maneuvers.last.type, ManeuverType.arrive);
      expect(plan.maneuvers.length, greaterThan(2));
      final List<double> distances = plan.maneuvers.map((maneuver) => maneuver.distanceFromStart).toList();
      expect(distances, orderedEquals([...distances]..sort()));
    });

    test("never repeats a street within a few meters", () {
      final RoutePlan plan = _route(graph, northPoint, southPoint, TravelMode.car)!;
      for (var index = 2; index < plan.maneuvers.length - 1; index++) {
        final Maneuver previous = plan.maneuvers[index - 1];
        final Maneuver current = plan.maneuvers[index];
        final bool isTooClose = current.distanceFromStart - previous.distanceFromStart < 30;
        expect(isTooClose && current.streetName == previous.streetName, isFalse, reason: current.instruction);
      }
    });

    test("never tells to continue onto the street it is already on", () {
      final RoutePlan plan = _route(graph, northPoint, southPoint, TravelMode.car)!;
      for (var index = 1; index < plan.maneuvers.length; index++) {
        final Maneuver step = plan.maneuvers[index];
        final bool isStraight = step.type == ManeuverType.straight;
        expect(isStraight && step.streetName == plan.maneuvers[index - 1].streetName, isFalse);
      }
    });

    test("routes in well under a second", () {
      final stopwatch = Stopwatch()..start();
      _route(graph, northPoint, southPoint, TravelMode.walk);
      expect(stopwatch.elapsedMilliseconds, lessThan(1000));
    });
  });

  group("RoadGraph rules", () {
    test("adds a junction where two ground roads cross without a shared point", () {
      final graph = RoadGraph.build([
        ..._grid(),
        _road([(100, 2100), (100, 3000)], name: "North Spur"),
        _road([(0, 2100), (200, 2100)], name: "Cross Street"),
        _road([(0, 2000), (0, 2100)]),
      ]);
      final RoutePlan? plan = _route(graph, _at(100, 2900), _at(1000, 1000), TravelMode.car);
      expect(plan, isNotNull);
    });

    test("does not join a bridge to the road it passes over", () {
      final graph = RoadGraph.build([
        ..._grid(),
        _road([(100, -3000), (100, 100)], name: "Bridge", flags: RoadFlags.bridgeOrTunnel),
      ]);
      final int? bridgeNode = graph.nearestNode(_at(100, -2900), TravelMode.walk);
      expect(bridgeNode, isNull, reason: "an unconnected bridge is not part of the network");
    });

    test("respects one way streets for cars but not for walking", () {
      final graph = RoadGraph.build([
        ..._grid(),
        _road([(0, -400), (2000, -400)], name: "One Way", flags: RoadFlags.oneWay),
        _road([(0, -400), (0, 0)]),
        _road([(2000, -400), (2000, 0)]),
      ]);
      final RoutePlan carAgainst = _route(graph, _at(1900, -400), _at(100, -400), TravelMode.car)!;
      final RoutePlan walkAgainst = _route(graph, _at(1900, -400), _at(100, -400), TravelMode.walk)!;
      expect(walkAgainst.distanceMeters, lessThan(carAgainst.distanceMeters));
    });

    test("keeps cars off footways", () {
      final graph = RoadGraph.build([
        ..._grid(),
        _road([(0, 0), (2000, 2000)], roadClass: RoadClass.footway),
      ]);
      final RoutePlan car = _route(graph, _at(0, 0), _at(2000, 2000), TravelMode.car)!;
      final RoutePlan walk = _route(graph, _at(0, 0), _at(2000, 2000), TravelMode.walk)!;
      expect(walk.distanceMeters, lessThan(car.distanceMeters));
    });

    test("ignores short renames and spelling changes along one street", () {
      final graph = RoadGraph.build([
        ..._grid(),
        _road([(1000, 2000), (1000, 3000)], name: "Kanti Path"),
        _road([(1000, 3000), (1000, 3060)], name: "Aspatal Marg"),
        _road([(1000, 3060), (1000, 5000)], name: "kanti path"),
        _road([(1000, 3000), (1200, 3000)], name: "Side A"),
        _road([(1000, 3060), (800, 3060)], name: "Side B"),
      ]);
      final RoutePlan plan = _route(graph, _at(1000, 2200), _at(1000, 4900), TravelMode.car)!;
      expect(plan.maneuvers.map((step) => step.type), [ManeuverType.depart, ManeuverType.arrive]);
    });

    test("says turn right onto the new street", () {
      final graph = RoadGraph.build(_grid());
      final RoutePlan plan = _route(graph, _at(1000, 2000), _at(1600, 1000), TravelMode.walk)!;
      final Iterable<Maneuver> turns = plan.maneuvers.where(
        (maneuver) => maneuver.type != ManeuverType.depart && maneuver.type != ManeuverType.arrive,
      );
      expect(
        turns.first.instruction,
        anyOf("Turn right onto Row 5", "Turn right onto Column 6", "Turn left onto Column 6"),
      );
      expect(plan.maneuvers.first.instruction, startsWith("Head "));
    });
  });

  group("RouteFollower", () {
    final graph = RoadGraph.build(_grid());
    final RoutePlan plan = _route(graph, _at(0, 2000), _at(2000, 2000), TravelMode.walk)!;

    test("tracks progress along the route", () {
      final follower = RouteFollower(plan);
      final NavigationProgress progress = follower.update(follower.pointAlong(500));
      expect(progress.distanceTravelled, closeTo(500, 5));
      expect(progress.distanceRemaining, closeTo(follower.totalDistance - 500, 5));
      expect(progress.distanceFromRoute, lessThan(1));
      expect(progress.hasArrived, isFalse);
    });

    test("notices leaving the route and arriving", () {
      final follower = RouteFollower(plan);
      final NavigationProgress away = follower.update(_at(1000, 1600));
      expect(away.distanceFromRoute, greaterThan(RouteFollower.offRouteMeters));
      expect(follower.update(plan.end).hasArrived, isTrue);
    });
  });

  test("PaceTracker needs recent movement over at least ten seconds", () {
    final pace = PaceTracker();
    final start = DateTime(2026, 12, 11, 9);
    pace.add(start, 0);
    expect(pace.speed(start), isNull);
    pace.add(start.add(const Duration(seconds: 20)), 100);
    expect(pace.speed(start.add(const Duration(seconds: 20))), closeTo(5, 0.01));
    expect(pace.speed(start.add(const Duration(minutes: 5))), isNull);
  });
}
