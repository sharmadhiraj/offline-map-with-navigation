import 'package:latlong2/latlong.dart';
import 'package:offline_map_with_navigation/models/maneuver.dart';
import 'package:offline_map_with_navigation/models/travel_mode.dart';

class RoutePlan {
  const RoutePlan({
    required this.mode,
    required this.points,
    required this.distanceMeters,
    required this.durationSeconds,
    required this.maneuvers,
  });

  final TravelMode mode;
  final List<LatLng> points;
  final double distanceMeters;
  final double durationSeconds;
  final List<Maneuver> maneuvers;

  LatLng get start => points.first;

  LatLng get end => points.last;
}

class RoutePlanningException implements Exception {
  const RoutePlanningException(this.message);

  final String message;

  @override
  String toString() => message;
}
