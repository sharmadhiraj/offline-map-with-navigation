import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

enum LocationAccess { granted, serviceDisabled, denied, deniedForever }

class LocationFix {
  const LocationFix({required this.point, required this.time, this.heading});

  final LatLng point;
  final DateTime time;

  /// Direction of travel in degrees, when moving.
  final double? heading;
}

/// The device location as a stream of usable fixes.
class LocationTracker {
  static const _maxAccuracyMeters = 40.0;
  static const _acceptAnyAfter = Duration(seconds: 30);

  Future<LocationAccess> requestAccess() async {
    if (!kIsWeb && !await Geolocator.isLocationServiceEnabled()) return LocationAccess.serviceDisabled;
    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
    return switch (permission) {
      LocationPermission.always || LocationPermission.whileInUse => LocationAccess.granted,
      LocationPermission.deniedForever => LocationAccess.deniedForever,
      _ => LocationAccess.denied,
    };
  }

  Future<bool> hasAccess() async {
    final LocationPermission permission = await Geolocator.checkPermission();
    return permission == LocationPermission.always || permission == LocationPermission.whileInUse;
  }

  /// One fix for planning a route, or null when none arrives in time.
  Future<LatLng?> currentPoint() async {
    try {
      final Position position = await Geolocator.getCurrentPosition().timeout(const Duration(seconds: 15));
      return LatLng(position.latitude, position.longitude);
    } on Exception {
      return null;
    }
  }

  Future<void> openSettings(LocationAccess access) async {
    if (access == LocationAccess.serviceDisabled) {
      await Geolocator.openLocationSettings();
    } else {
      await Geolocator.openAppSettings();
    }
  }

  /// Skips inaccurate fixes, unless nothing better arrived for 30 seconds.
  Stream<LocationFix> fixes() {
    late StreamController<LocationFix> controller;
    StreamSubscription<Position>? subscription;
    var lastAccepted = DateTime.now();
    controller = StreamController<LocationFix>(
      onListen: () {
        subscription = Geolocator.getPositionStream(locationSettings: const LocationSettings(distanceFilter: 5))
            .listen((position) {
              final now = DateTime.now();
              final bool isAccurate = position.accuracy <= _maxAccuracyMeters;
              if (!isAccurate && now.difference(lastAccepted) < _acceptAnyAfter) return;
              lastAccepted = now;
              controller.add(
                LocationFix(
                  point: LatLng(position.latitude, position.longitude),
                  time: now,
                  heading: position.speed > 1 && position.heading >= 0 ? position.heading : null,
                ),
              );
            }, onError: controller.addError);
      },
      onCancel: () => subscription?.cancel(),
    );
    return controller.stream;
  }
}
