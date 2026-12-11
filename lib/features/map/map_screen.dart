import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:offline_map_with_navigation/data/app_services.dart';
import 'package:offline_map_with_navigation/data/location_tracker.dart';
import 'package:offline_map_with_navigation/features/areas/areas_screen.dart';
import 'package:offline_map_with_navigation/features/download/download_area_screen.dart';
import 'package:offline_map_with_navigation/features/map/widgets/map_markers.dart';
import 'package:offline_map_with_navigation/features/map/widgets/map_top_bar.dart';
import 'package:offline_map_with_navigation/features/navigation/navigation_controller.dart';
import 'package:offline_map_with_navigation/features/navigation/navigation_panels.dart';
import 'package:offline_map_with_navigation/features/route/route_panel.dart';
import 'package:offline_map_with_navigation/features/search/search_screen.dart';
import 'package:offline_map_with_navigation/models/map_area.dart';
import 'package:offline_map_with_navigation/models/place.dart';
import 'package:offline_map_with_navigation/models/route_plan.dart';
import 'package:offline_map_with_navigation/models/travel_mode.dart';
import 'package:offline_map_with_navigation/widgets/base_map.dart';

class MapScreen extends StatefulWidget {
  const MapScreen({required this.services, super.key});

  final AppServices services;

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  static const _followZoom = 17.0;

  final MapController _mapController = MapController();
  late final NavigationController _navigation = NavigationController(
    planner: widget.services.planner,
    tracker: widget.services.tracker,
  );

  StreamSubscription<LocationFix>? _locationUpdates;
  LocationFix? _myLocation;
  bool _isFollowing = false;
  MapArea? _areaInView;

  Place? _destination;
  LatLng? _customStart;
  LatLng? _routeFrom;
  TravelMode _mode = TravelMode.car;
  RoutePlan? _plan;
  String? _routeError;
  bool _isRouting = false;
  int _routeRequest = 0;

  AppServices get _services => widget.services;

  @override
  void initState() {
    super.initState();
    _navigation.addListener(_onNavigationChanged);
    _services.repository.addListener(_updateAreaInView);
    unawaited(_startLocation(askPermission: false));
  }

  @override
  void dispose() {
    _navigation
      ..removeListener(_onNavigationChanged)
      ..dispose();
    _services.repository.removeListener(_updateAreaInView);
    unawaited(_locationUpdates?.cancel());
    super.dispose();
  }

  Future<bool> _startLocation({required bool askPermission}) async {
    if (_locationUpdates != null) return true;
    final LocationTracker tracker = _services.tracker;
    final LocationAccess access = askPermission
        ? await tracker.requestAccess()
        : (await tracker.hasAccess() ? LocationAccess.granted : LocationAccess.denied);
    if (access != LocationAccess.granted) {
      if (askPermission) _showLocationProblem(access);
      return false;
    }
    if (!mounted) return false;
    _locationUpdates = tracker.fixes().listen((fix) {
      final isFirstFix = _myLocation == null;
      setState(() => _myLocation = fix);
      if (isFirstFix && _destination == null) _mapController.move(fix.point, 15);
      if (_isFollowing && !_navigation.isActive) _mapController.move(fix.point, _mapController.camera.zoom);
    });
    return true;
  }

  void _showLocationProblem(LocationAccess access) {
    final String message = switch (access) {
      LocationAccess.serviceDisabled => "Location is turned off.",
      LocationAccess.deniedForever => "Location permission is off for this app.",
      _ => "Location permission was not given.",
    };
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        persist: false,
        action: access == LocationAccess.denied
            ? null
            : SnackBarAction(label: "Settings", onPressed: () => _services.tracker.openSettings(access)),
      ),
    );
  }

  Future<void> _showMyLocation() async {
    if (!await _startLocation(askPermission: true)) return;
    final LocationFix? location = _myLocation;
    setState(() => _isFollowing = true);
    if (location != null) _mapController.move(location.point, _followZoom);
  }

  void _onMapEvent(MapEvent event) {
    final bool isUserGesture = event.source != MapEventSource.mapController && event.source != MapEventSource.fitCamera;
    if (event is MapEventMoveStart && isUserGesture && _isFollowing) setState(() => _isFollowing = false);
    if (event is MapEventMove || event is MapEventMoveEnd || event is MapEventFlingAnimationEnd) _updateAreaInView();
  }

  void _updateAreaInView() {
    final MapArea? area = _services.repository.areaAt(_mapController.camera.center);
    if (area?.id != _areaInView?.id && mounted) setState(() => _areaInView = area);
  }

  void _onNavigationChanged() {
    final LatLng? position = _navigation.position;
    if (_navigation.isActive && _isFollowing && position != null) {
      _mapController.move(position, _mapController.camera.zoom);
    }
    setState(() {});
  }

  Future<void> _openSearch() async {
    final Place? place = await Navigator.push(
      context,
      MaterialPageRoute<Place>(
        builder: (_) => SearchScreen(places: _services.repository.places(), near: _mapController.camera.center),
      ),
    );
    if (place == null) return;
    _mapController.move(place.point, 16);
    _setDestination(place);
  }

  Future<void> _openAreas() async {
    final MapCamera camera = _mapController.camera;
    final MapArea? area = await Navigator.push(
      context,
      MaterialPageRoute<MapArea>(
        builder: (_) => AreasScreen(services: _services, mapCenter: camera.center, mapZoom: camera.zoom),
      ),
    );
    if (area == null) return;
    _mapController.fitCamera(CameraFit.bounds(bounds: area.bounds, padding: const EdgeInsets.all(32)));
    _updateAreaInView();
  }

  Future<void> _openDownload({LatLng? center}) async {
    final MapCamera camera = _mapController.camera;
    await Navigator.push(
      context,
      MaterialPageRoute<bool>(
        builder: (_) => DownloadAreaScreen(
          services: _services,
          initialCenter: center ?? camera.center,
          initialZoom: center == null ? camera.zoom : 13,
        ),
      ),
    );
    _updateAreaInView();
    if (_destination != null && _plan == null) unawaited(_planRoute());
  }

  Future<void> _onLongPress(LatLng point) async {
    final place = Place(
      name: "${point.latitude.toStringAsFixed(5)}, ${point.longitude.toStringAsFixed(5)}",
      category: "dropped pin",
      point: point,
    );
    final _PinChoice? choice = await showModalBottomSheet<_PinChoice>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.directions),
              title: const Text("Directions to here"),
              subtitle: Text(place.name),
              onTap: () => Navigator.pop(context, _PinChoice.destination),
            ),
            ListTile(
              leading: const Icon(Icons.trip_origin),
              title: const Text("Start from here"),
              onTap: () => Navigator.pop(context, _PinChoice.start),
            ),
          ],
        ),
      ),
    );
    switch (choice) {
      case _PinChoice.destination:
        _setDestination(place);
      case _PinChoice.start:
        setState(() => _customStart = point);
        if (_destination != null) unawaited(_planRoute());
      case null:
        return;
    }
  }

  void _setDestination(Place place) {
    setState(() => _destination = place);
    unawaited(_planRoute());
  }

  Future<void> _planRoute() async {
    final Place? destination = _destination;
    if (destination == null) return;
    final int request = ++_routeRequest;
    setState(() {
      _isRouting = true;
      _plan = null;
      _routeError = null;
    });
    LatLng? from = _customStart ?? _myLocation?.point;
    if (from == null && await _startLocation(askPermission: true)) from = await _services.tracker.currentPoint();
    if (!mounted || request != _routeRequest) return;
    _routeFrom = from;
    if (from == null) {
      setState(() {
        _isRouting = false;
        _routeError = "Your location is unknown. Long-press the map to pick a start.";
      });
      return;
    }
    try {
      final RoutePlan plan = await _services.planner.plan(from: from, to: destination.point, mode: _mode);
      if (!mounted || request != _routeRequest) return;
      setState(() => _plan = plan);
      WidgetsBinding.instance.addPostFrameCallback((_) => _fitRoute(plan));
    } on RoutePlanningException catch (error) {
      if (mounted && request == _routeRequest) setState(() => _routeError = error.message);
    } finally {
      if (mounted && request == _routeRequest) setState(() => _isRouting = false);
    }
  }

  void _fitRoute(RoutePlan plan) {
    if (!mounted) return;
    _mapController.fitCamera(
      CameraFit.coordinates(coordinates: plan.points, padding: const EdgeInsets.fromLTRB(48, 180, 88, 48)),
    );
  }

  void _closeRoute() {
    _routeRequest++;
    setState(() {
      _destination = null;
      _customStart = null;
      _plan = null;
      _routeError = null;
      _isRouting = false;
    });
  }

  void _startNavigation({required bool preview}) {
    final RoutePlan? plan = _plan;
    if (plan == null) return;
    setState(() => _isFollowing = true);
    _mapController.move(plan.start, _followZoom);
    _navigation.start(plan, preview: preview);
  }

  @override
  Widget build(BuildContext context) {
    final Widget? panel = _buildPanel();
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        body: Column(
          children: [
            Expanded(
              child: MediaQuery.removePadding(context: context, removeBottom: panel != null, child: _buildMapArea()),
            ),
            if (panel != null) Material(elevation: 8, child: SafeArea(top: false, child: panel)),
          ],
        ),
      ),
    );
  }

  Widget _buildMapArea() {
    return Stack(
      children: [
        _buildMap(),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: _navigation.isActive && _navigation.progress != null
                ? NextTurnBanner(progress: _navigation.progress!)
                : MapTopBar(
                    areaInView: _areaInView,
                    onSearch: _openSearch,
                    onAreas: _openAreas,
                    onDownloadHere: _openDownload,
                  ),
          ),
        ),
        Positioned(right: 0, bottom: 0, child: SafeArea(child: _buildLocationButton())),
      ],
    );
  }

  Widget _buildMap() {
    final bool navigating = _navigation.isActive;
    final LatLng? user = navigating ? _navigation.progress?.snappedPoint : _myLocation?.point;
    return BaseMap(
      services: _services,
      controller: _mapController,
      onLongPress: navigating ? null : _onLongPress,
      onMapEvent: _onMapEvent,
      children: [
        RouteLayers(
          routePoints: (navigating ? _navigation.plan?.points : _plan?.points) ?? const [],
          start: navigating ? null : _customStart,
          destination: _destination?.point,
          user: user,
          heading: navigating ? _navigation.heading : _myLocation?.heading,
        ),
      ],
    );
  }

  Widget _buildLocationButton() {
    final ColorScheme colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: FloatingActionButton(
        onPressed: _showMyLocation,
        tooltip: "Show my location",
        backgroundColor: _isFollowing ? colors.primary : colors.surfaceContainerHigh,
        foregroundColor: _isFollowing ? colors.onPrimary : colors.primary,
        child: const Icon(Icons.my_location),
      ),
    );
  }

  Widget? _buildPanel() {
    if (_navigation.isActive) return NavigationStrip(controller: _navigation);
    final Place? destination = _destination;
    if (destination == null) return null;
    final LatLng? outsidePoint = [
      _routeFrom,
      destination.point,
    ].firstWhere((point) => point != null && _services.repository.areaAt(point) == null, orElse: () => null);
    return RoutePanel(
      destinationName: destination.name,
      startLabel: _customStart == null ? "From your location" : "From the point you picked",
      mode: _mode,
      plan: _plan,
      error: _routeError,
      isLoading: _isRouting,
      onModeChanged: (mode) {
        setState(() => _mode = mode);
        unawaited(_planRoute());
      },
      onStart: () => _startNavigation(preview: false),
      onPreview: () => _startNavigation(preview: true),
      onClose: _closeRoute,
      onDownloadArea: outsidePoint == null || _isRouting ? null : () => _openDownload(center: outsidePoint),
    );
  }
}

enum _PinChoice { destination, start }
