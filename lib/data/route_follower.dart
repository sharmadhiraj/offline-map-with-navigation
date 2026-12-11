import 'dart:math' as math;

import 'package:latlong2/latlong.dart';
import 'package:offline_map_with_navigation/models/maneuver.dart';
import 'package:offline_map_with_navigation/models/route_plan.dart';

class NavigationProgress {
  const NavigationProgress({
    required this.snappedPoint,
    required this.distanceTravelled,
    required this.distanceRemaining,
    required this.distanceFromRoute,
    required this.nextManeuver,
    required this.distanceToNextManeuver,
    required this.hasArrived,
  });

  final LatLng snappedPoint;
  final double distanceTravelled;
  final double distanceRemaining;
  final double distanceFromRoute;
  final Maneuver nextManeuver;
  final double distanceToNextManeuver;
  final bool hasArrived;
}

/// Matches location fixes to a route: how far along, what comes next, and whether the user left it.
class RouteFollower {
  RouteFollower(this.plan) {
    for (var index = 1; index < plan.points.length; index++) {
      _distances.add(_distances.last + _distance(plan.points[index - 1], plan.points[index]));
    }
  }

  static const arrivalMeters = 25.0;
  static const offRouteMeters = 40.0;
  static const _lookBackSegments = 5;
  static const _distance = Distance();

  final RoutePlan plan;
  final List<double> _distances = [0];
  int _segment = 0;

  NavigationProgress update(LatLng position) {
    double bestDistance = double.infinity;
    int bestSegment = _segment;
    LatLng bestPoint = plan.points[_segment];
    for (int index = math.max(0, _segment - _lookBackSegments); index < plan.points.length - 1; index++) {
      final LatLng candidate = _closestOnSegment(position, plan.points[index], plan.points[index + 1]);
      final double distance = _distance(position, candidate);
      if (distance < bestDistance) {
        bestDistance = distance;
        bestSegment = index;
        bestPoint = candidate;
      }
    }
    _segment = bestSegment;
    final double travelled = _distances[bestSegment] + _distance(plan.points[bestSegment], bestPoint);
    final double remaining = math.max(0, _distances.last - travelled);
    final Maneuver next = plan.maneuvers.firstWhere(
      (maneuver) => maneuver.distanceFromStart > travelled + 5,
      orElse: () => plan.maneuvers.last,
    );
    return NavigationProgress(
      snappedPoint: bestPoint,
      distanceTravelled: travelled,
      distanceRemaining: remaining,
      distanceFromRoute: bestDistance,
      nextManeuver: next,
      distanceToNextManeuver: math.max(0, next.distanceFromStart - travelled),
      hasArrived: _distance(position, plan.end) <= arrivalMeters,
    );
  }

  /// The point at a distance along the route, used to preview a route.
  LatLng pointAlong(double meters) {
    if (meters <= 0) return plan.start;
    for (var index = 1; index < _distances.length; index++) {
      if (_distances[index] < meters) continue;
      final double length = _distances[index] - _distances[index - 1];
      final double ratio = length == 0 ? 0.0 : (meters - _distances[index - 1]) / length;
      final LatLng from = plan.points[index - 1];
      final LatLng to = plan.points[index];
      return LatLng(
        from.latitude + (to.latitude - from.latitude) * ratio,
        from.longitude + (to.longitude - from.longitude) * ratio,
      );
    }
    return plan.end;
  }

  double get totalDistance => _distances.last;

  static LatLng _closestOnSegment(LatLng point, LatLng from, LatLng to) {
    final double scale = math.cos(point.latitude * math.pi / 180);
    final double dx = (to.longitude - from.longitude) * scale;
    final double dy = to.latitude - from.latitude;
    final double lengthSquared = dx * dx + dy * dy;
    if (lengthSquared == 0) return from;
    final double px = (point.longitude - from.longitude) * scale;
    final double py = point.latitude - from.latitude;
    final double ratio = ((px * dx + py * dy) / lengthSquared).clamp(0.0, 1.0);
    return LatLng(from.latitude + dy * ratio, from.longitude + (to.longitude - from.longitude) * ratio);
  }
}

/// Recent walking or driving speed, for the arrival time.
class PaceTracker {
  static const _maxFixes = 6;
  static const _minimumSpan = Duration(seconds: 10);
  static const _maximumAge = Duration(seconds: 60);
  static const _minimumSpeed = 0.3;

  final List<(DateTime, double)> _samples = [];

  void add(DateTime time, double distanceTravelled) {
    _samples.add((time, distanceTravelled));
    if (_samples.length > _maxFixes) _samples.removeAt(0);
  }

  /// Meters per second, or null without enough recent movement.
  double? speed(DateTime now) {
    if (_samples.length < 2) return null;
    final (DateTime firstTime, double firstDistance) = _samples.first;
    final (DateTime lastTime, double lastDistance) = _samples.last;
    final Duration span = lastTime.difference(firstTime);
    if (span < _minimumSpan || now.difference(lastTime) > _maximumAge) return null;
    final double speed = (lastDistance - firstDistance) / (span.inMilliseconds / 1000);
    return speed >= _minimumSpeed ? speed : null;
  }
}
