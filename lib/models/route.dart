import 'package:latlong2/latlong.dart';
import 'package:offline_map_with_navigation/utils/common.dart';

class RouteData {
  final List<StepData> steps;
  final String summary;

  final double duration;
  final double distance;

  const RouteData({
    required this.steps,
    required this.summary,
    required this.duration,
    required this.distance,
  });

  factory RouteData.fromJson(Map<String, dynamic> json) {
    return RouteData(
      steps: StepData.parseList(json["steps"]),
      summary: json["summary"],
      duration: CommonUtil.parseDouble(json["duration"]),
      distance: CommonUtil.parseDouble(json["distance"]),
    );
  }
}

class StepData {
  final Maneuver maneuver;
  final String name;
  final String? ref;
  final double duration;
  final double distance;
  final List<LatLng> intersections;

  const StepData({
    required this.maneuver,
    required this.name,
    required this.ref,
    required this.duration,
    required this.distance,
    required this.intersections,
  });

  factory StepData.fromJson(Map<String, dynamic> json) {
    return StepData(
      maneuver: Maneuver.fromJson(json["maneuver"]),
      name: json["name"],
      ref: json["ref"],
      duration: CommonUtil.parseDouble(json["duration"]),
      distance: CommonUtil.parseDouble(json["distance"]),
      intersections: (json["intersections"] as List)
          .map((e) => CommonUtil.toLatLng(e["location"]))
          .toList(),
    );
  }

  String? getText() {
    return (ref == null || ref!.isEmpty) ? null : "$name ($ref)";
  }

  static List<StepData> parseList(dynamic jsonList) {
    if (jsonList == null || jsonList is! List || jsonList.isEmpty) {
      return [];
    }
    return jsonList.map((json) => StepData.fromJson(json)).toList();
  }
}

class Maneuver {
  final int? exit;
  final int bearingAfter;
  final String? modifier;
  final String type;

  const Maneuver({
    required this.exit,
    required this.bearingAfter,
    required this.modifier,
    required this.type,
  });

  factory Maneuver.fromJson(Map<String, dynamic> json) {
    return Maneuver(
      exit: json["exit"],
      bearingAfter: json["bearing_after"],
      modifier: json["modifier"],
      type: json["type"],
    );
  }

  String getText() {
    if (type == "depart") {
      return "Head ${getDirection()}";
    }
    return "${type.replaceAll("end of road", "turn")} ${modifier ?? ""}";
  }

  String getDirection() {
    if (bearingAfter >= 337.5 || bearingAfter < 22.5) {
      return 'North';
    } else if (bearingAfter >= 22.5 && bearingAfter < 67.5) {
      return 'North-East';
    } else if (bearingAfter >= 67.5 && bearingAfter < 112.5) {
      return 'East';
    } else if (bearingAfter >= 112.5 && bearingAfter < 157.5) {
      return 'South-East';
    } else if (bearingAfter >= 157.5 && bearingAfter < 202.5) {
      return 'South';
    } else if (bearingAfter >= 202.5 && bearingAfter < 247.5) {
      return 'South-West';
    } else if (bearingAfter >= 247.5 && bearingAfter < 292.5) {
      return 'West';
    } else if (bearingAfter >= 292.5 && bearingAfter < 337.5) {
      return 'North-West';
    } else {
      return 'Unknown';
    }
  }
}
