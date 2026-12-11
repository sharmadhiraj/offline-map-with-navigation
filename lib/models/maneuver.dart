import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

enum ManeuverType {
  depart(Icons.navigation_outlined, "Head"),
  straight(Icons.straight, "Continue"),
  slightLeft(Icons.turn_slight_left, "Keep left"),
  left(Icons.turn_left, "Turn left"),
  sharpLeft(Icons.turn_sharp_left, "Turn sharp left"),
  slightRight(Icons.turn_slight_right, "Keep right"),
  right(Icons.turn_right, "Turn right"),
  sharpRight(Icons.turn_sharp_right, "Turn sharp right"),
  uTurn(Icons.u_turn_left, "Make a U-turn"),
  arrive(Icons.flag_outlined, "Arrive at your destination");

  const ManeuverType(this.icon, this.verb);

  final IconData icon;
  final String verb;

  static ManeuverType fromTurnAngle(double degrees) {
    final double size = degrees.abs();
    final bool isRight = degrees > 0;
    if (size < 30) return straight;
    if (size < 60) return isRight ? slightRight : slightLeft;
    if (size < 140) return isRight ? right : left;
    if (size < 170) return isRight ? sharpRight : sharpLeft;
    return uTurn;
  }
}

class Maneuver {
  const Maneuver({
    required this.type,
    required this.point,
    required this.distanceFromStart,
    required this.streetName,
    this.compassDirection = "",
  });

  final ManeuverType type;
  final LatLng point;
  final double distanceFromStart;
  final String streetName;
  final String compassDirection;

  String get instruction {
    return switch (type) {
      ManeuverType.depart => streetName.isEmpty ? "Head $compassDirection" : "Head $compassDirection on $streetName",
      ManeuverType.arrive => type.verb,
      _ => streetName.isEmpty ? type.verb : "${type.verb} onto $streetName",
    };
  }
}
