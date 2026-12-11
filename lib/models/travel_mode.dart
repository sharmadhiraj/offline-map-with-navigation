import 'package:material_ui/material_ui.dart';
import 'package:offline_map_with_navigation/models/road_line.dart';

enum TravelMode {
  car("Car", Icons.directions_car_outlined, followsOneWay: true, maxSpeedKmh: 100),
  bike("Bike", Icons.directions_bike_outlined, followsOneWay: true, maxSpeedKmh: 18),
  walk("Walk", Icons.directions_walk_outlined, followsOneWay: false, maxSpeedKmh: 5);

  const TravelMode(this.label, this.icon, {required this.followsOneWay, required this.maxSpeedKmh});

  final String label;
  final IconData icon;
  final bool followsOneWay;
  final double maxSpeedKmh;

  /// Speed in km/h on a road, or null when this mode may not use it.
  double? speedOn(RoadClass roadClass, int flags) {
    if (flags & RoadFlags.noAccess != 0) return null;
    return switch (this) {
      car => _carSpeed(roadClass, flags),
      bike => _bikeSpeed(roadClass, flags),
      walk => _walkSpeed(roadClass, flags),
    };
  }

  bool allows(RoadClass roadClass, int flags) {
    if (speedOn(roadClass, flags) == null) return false;
    final isOneWay = flags & (RoadFlags.oneWay | RoadFlags.oneWayReversed) != 0;
    final isAgainst = flags & RoadFlags.againstLineDirection != 0;
    final isReversed = flags & RoadFlags.oneWayReversed != 0;
    if (!followsOneWay || !isOneWay) return true;
    return isAgainst == isReversed;
  }

  static double? _carSpeed(RoadClass roadClass, int flags) {
    if (flags & RoadFlags.ramp != 0) return 40;
    return switch (roadClass) {
      RoadClass.motorway => 100,
      RoadClass.trunk => 70,
      RoadClass.primary => 50,
      RoadClass.secondary => 40,
      RoadClass.tertiary => 35,
      RoadClass.minor => 25,
      RoadClass.service => 12,
      RoadClass.track => 10,
      _ => null,
    };
  }

  static double? _bikeSpeed(RoadClass roadClass, int flags) {
    if (flags & RoadFlags.bicycleForbidden != 0) return null;
    final isAllowed = flags & RoadFlags.bicycleAllowed != 0;
    return switch (roadClass) {
      RoadClass.motorway => isAllowed ? 16 : null,
      RoadClass.steps => null,
      RoadClass.footway || RoadClass.pedestrian => isAllowed ? 12 : 6,
      RoadClass.track => 12,
      RoadClass.cycleway => 18,
      _ => 16,
    };
  }

  static double? _walkSpeed(RoadClass roadClass, int flags) {
    if (flags & RoadFlags.footForbidden != 0) return null;
    final isAllowed = flags & RoadFlags.footAllowed != 0;
    return switch (roadClass) {
      RoadClass.motorway => isAllowed ? 5 : null,
      RoadClass.steps => 3,
      _ => 5,
    };
  }
}
