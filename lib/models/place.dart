import 'package:latlong2/latlong.dart';

class Place {
  const Place({required this.name, required this.category, required this.point});

  factory Place.fromJson(List<dynamic> json) {
    return Place(
      name: json[0] as String,
      category: json[1] as String,
      point: LatLng((json[2] as num).toDouble(), (json[3] as num).toDouble()),
    );
  }

  final String name;
  final String category;
  final LatLng point;

  String get categoryLabel {
    final String words = category.replaceAll("_", " ");
    return words.isEmpty ? "Place" : "${words[0].toUpperCase()}${words.substring(1)}";
  }

  static List<Place> parseList(dynamic list) {
    if (list is! List) return [];
    return list.whereType<List<dynamic>>().map(Place.fromJson).toList();
  }

  List<Object> toJson() => [name, category, _round(point.latitude), _round(point.longitude)];

  static double _round(double value) => (value * 1e6).roundToDouble() / 1e6;
}
