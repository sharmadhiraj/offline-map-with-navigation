import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';
import 'package:offline_map_with_navigation/data/location_tracker.dart';
import 'package:offline_map_with_navigation/data/route_follower.dart';
import 'package:offline_map_with_navigation/data/route_planner.dart';
import 'package:offline_map_with_navigation/models/route_plan.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

/// Turn by turn guidance for one route, from GPS fixes or a simulated preview drive.
class NavigationController extends ChangeNotifier {
  NavigationController({required this.planner, required this.tracker});

  static const _offRouteFixesBeforeReroute = 3;
  static const _previewTick = Duration(milliseconds: 250);
  static const _previewSpeedUp = 4.0;

  final RoutePlanner planner;
  final LocationTracker tracker;

  RoutePlan? plan;
  RouteFollower? _follower;
  NavigationProgress? progress;
  LatLng? position;
  double? heading;
  bool isPreview = false;
  bool isRerouting = false;
  String? message;

  final PaceTracker _pace = PaceTracker();
  StreamSubscription<LocationFix>? _fixes;
  Timer? _previewTimer;
  int _offRouteFixes = 0;

  bool get isActive => plan != null;

  bool get hasArrived => progress?.hasArrived ?? false;

  /// Seconds left, from the recent pace when moving, else from the route estimate.
  double get secondsRemaining {
    final RoutePlan? route = plan;
    final NavigationProgress? current = progress;
    if (route == null || current == null) return 0;
    final double? speed = isPreview ? null : _pace.speed(DateTime.now());
    if (speed != null) return current.distanceRemaining / speed;
    if (route.distanceMeters == 0) return 0;
    return route.durationSeconds * current.distanceRemaining / route.distanceMeters;
  }

  void start(RoutePlan route, {bool preview = false}) {
    _stopUpdates();
    plan = route;
    _follower = RouteFollower(route);
    isPreview = preview;
    message = null;
    _offRouteFixes = 0;
    _onPosition(route.start, DateTime.now());
    unawaited(WakelockPlus.enable());
    if (preview) {
      _startPreview();
    } else {
      _fixes = tracker.fixes().listen(
        (fix) {
          heading = fix.heading;
          _onPosition(fix.point, fix.time);
        },
        onError: (Object _) {
          message = "Location is not available.";
          notifyListeners();
        },
      );
    }
    notifyListeners();
  }

  void stop() {
    _stopUpdates();
    plan = null;
    _follower = null;
    progress = null;
    message = null;
    isRerouting = false;
    unawaited(WakelockPlus.disable());
    notifyListeners();
  }

  void _startPreview() {
    var travelled = 0.0;
    final double metersPerTick =
        plan!.distanceMeters / plan!.durationSeconds * _previewSpeedUp * _previewTick.inMilliseconds / 1000;
    _previewTimer = Timer.periodic(_previewTick, (timer) {
      final RouteFollower? follower = _follower;
      if (follower == null) return timer.cancel();
      travelled += metersPerTick;
      final LatLng point = follower.pointAlong(travelled);
      _onPosition(point, DateTime.now());
      if (travelled >= follower.totalDistance) timer.cancel();
    });
  }

  void _onPosition(LatLng point, DateTime time) {
    final RouteFollower? follower = _follower;
    if (follower == null) return;
    position = point;
    final NavigationProgress current = follower.update(point);
    progress = current;
    _pace.add(time, current.distanceTravelled);
    if (current.hasArrived) {
      _stopUpdates();
      message = "You have arrived.";
    } else if (!isPreview) {
      _checkOffRoute(current, point);
    }
    notifyListeners();
  }

  void _checkOffRoute(NavigationProgress current, LatLng point) {
    if (current.distanceFromRoute <= RouteFollower.offRouteMeters) {
      _offRouteFixes = 0;
      return;
    }
    _offRouteFixes++;
    if (_offRouteFixes >= _offRouteFixesBeforeReroute && !isRerouting) unawaited(_reroute(point));
  }

  Future<void> _reroute(LatLng from) async {
    final RoutePlan? route = plan;
    if (route == null) return;
    isRerouting = true;
    notifyListeners();
    try {
      final RoutePlan newPlan = await planner.plan(from: from, to: route.end, mode: route.mode);
      if (plan == null) return;
      plan = newPlan;
      _follower = RouteFollower(newPlan);
      _offRouteFixes = 0;
      message = null;
    } on RoutePlanningException catch (error) {
      message = error.message;
    } finally {
      isRerouting = false;
      notifyListeners();
    }
  }

  void _stopUpdates() {
    unawaited(_fixes?.cancel());
    _fixes = null;
    _previewTimer?.cancel();
    _previewTimer = null;
  }

  @override
  void dispose() {
    _stopUpdates();
    super.dispose();
  }
}
