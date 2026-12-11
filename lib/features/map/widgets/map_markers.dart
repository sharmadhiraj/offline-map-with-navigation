import 'dart:math' as math;

import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

/// The route line, start and destination pins, and the user's position.
class RouteLayers extends StatelessWidget {
  const RouteLayers({required this.routePoints, this.start, this.destination, this.user, this.heading, super.key});

  final List<LatLng> routePoints;
  final LatLng? start;
  final LatLng? destination;
  final LatLng? user;
  final double? heading;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    return Stack(
      children: [
        if (routePoints.length > 1) _buildRoute(colors),
        MarkerLayer(markers: _buildMarkers(colors)),
      ],
    );
  }

  Widget _buildRoute(ColorScheme colors) {
    return PolylineLayer(
      polylines: [
        Polyline(
          points: routePoints,
          strokeWidth: 6,
          color: colors.primary,
          borderStrokeWidth: 2,
          borderColor: Colors.white,
        ),
      ],
    );
  }

  List<Marker> _buildMarkers(ColorScheme colors) {
    final LatLng? startPoint = start;
    final LatLng? destinationPoint = destination;
    final LatLng? userPoint = user;
    return [
      if (startPoint != null)
        Marker(
          point: startPoint,
          width: 20,
          height: 20,
          child: _Dot(color: colors.tertiary),
        ),
      if (destinationPoint != null)
        Marker(
          point: destinationPoint,
          width: 44,
          height: 44,
          alignment: Alignment.topCenter,
          child: Icon(Icons.location_on, size: 44, color: colors.error),
        ),
      if (userPoint != null)
        Marker(
          point: userPoint,
          width: 36,
          height: 36,
          child: _UserMarker(heading: heading),
        ),
    ];
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 3),
      ),
    );
  }
}

class _UserMarker extends StatelessWidget {
  const _UserMarker({this.heading});

  final double? heading;

  @override
  Widget build(BuildContext context) {
    final double? direction = heading;
    final Color color = Colors.blue.shade700;
    return Semantics(
      label: "Your location",
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (direction != null)
            Transform.rotate(
              angle: direction * math.pi / 180,
              child: Icon(Icons.navigation, size: 36, color: color),
            )
          else
            SizedBox.square(dimension: 20, child: _Dot(color: color)),
        ],
      ),
    );
  }
}
