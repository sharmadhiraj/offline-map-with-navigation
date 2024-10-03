import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:offline_map_with_navigation/models/route.dart';

class NetworkUtil {
  static Future<RouteData> fetchRouteData(LatLng point1, LatLng point2) async {
    final String url =
        "https://routing.openstreetmap.de/routed-car/route/v1/driving/${point1.longitude},${point1.latitude};${point2.longitude},${point2.latitude}?overview=false&alternatives=false&steps=true";
    debugPrint(url);
    final http.Response response = await http.get(Uri.parse(url));
    return RouteData.fromJson(
      jsonDecode(response.body)["routes"][0]["legs"][0],
    );
  }
}
