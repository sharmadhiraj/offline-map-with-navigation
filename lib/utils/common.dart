import 'package:latlong2/latlong.dart';

class CommonUtil {
  static double parseDouble(dynamic value, {double defaultValue = 0}) {
    if (value == null) {
      return defaultValue;
    } else if (value is num) {
      return value.toDouble();
    } else if (value is String) {
      return double.tryParse(value) ?? defaultValue;
    } else {
      return defaultValue;
    }
  }

  static String formatDistance(double distance) {
    distance = (distance / 10).ceil() * 10;
    if (distance < 1000) {
      return "${distance.toStringAsFixed(0)} m";
    } else {
      return "${(distance / 1000).toStringAsFixed(1)} km";
    }
  }

  static String toStringWithoutZero(double value) {
    return (value % 1 == 0 ? value.toInt() : value.toStringAsFixed(1))
        .toString();
  }

  static String formatDuration(double totalSeconds) {
    final int hours = totalSeconds ~/ 3600;
    final int minutes = (totalSeconds % 3600) ~/ 60;

    if (hours > 0) {
      return '$hours hour${hours > 1 ? 's' : ''} $minutes minute${minutes != 1 ? 's' : ''}';
    } else {
      return '$minutes minute${minutes != 1 ? 's' : ''}';
    }
  }

  static LatLng toLatLng(List<dynamic> coordinates) {
    return LatLng(
      CommonUtil.parseDouble(coordinates[1]),
      CommonUtil.parseDouble(coordinates[0]),
    );
  }
}
