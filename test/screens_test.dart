import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:offline_map_with_navigation/data/app_services.dart';
import 'package:offline_map_with_navigation/data/area_repository.dart';
import 'package:offline_map_with_navigation/data/area_storage.dart';
import 'package:offline_map_with_navigation/data/location_tracker.dart';
import 'package:offline_map_with_navigation/data/map_style.dart';
import 'package:offline_map_with_navigation/data/route_follower.dart';
import 'package:offline_map_with_navigation/data/route_planner.dart';
import 'package:offline_map_with_navigation/features/areas/areas_screen.dart';
import 'package:offline_map_with_navigation/features/map/map_screen.dart';
import 'package:offline_map_with_navigation/features/navigation/navigation_controller.dart';
import 'package:offline_map_with_navigation/features/navigation/navigation_panels.dart';
import 'package:offline_map_with_navigation/features/route/route_panel.dart';
import 'package:offline_map_with_navigation/features/search/search_screen.dart';
import 'package:offline_map_with_navigation/models/map_area.dart';
import 'package:offline_map_with_navigation/models/maneuver.dart';
import 'package:offline_map_with_navigation/models/place.dart';
import 'package:offline_map_with_navigation/models/route_plan.dart';
import 'package:offline_map_with_navigation/models/travel_mode.dart';
import 'package:offline_map_with_navigation/widgets/map_attribution.dart';

import 'support/fixtures.dart';

class _NoLocation extends LocationTracker {
  @override
  Future<bool> hasAccess() async => false;
}

const _plan = RoutePlan(
  mode: TravelMode.car,
  points: [LatLng(27.6380, 85.5500), LatLng(27.6300, 85.5500), LatLng(27.6300, 85.5600)],
  distanceMeters: 1890,
  durationSeconds: 240,
  maneuvers: [
    Maneuver(
      type: ManeuverType.depart,
      point: LatLng(27.6380, 85.5500),
      distanceFromStart: 0,
      streetName: "Araniko Highway",
      compassDirection: "south",
    ),
    Maneuver(
      type: ManeuverType.left,
      point: LatLng(27.6300, 85.5500),
      distanceFromStart: 890,
      streetName: "A very long street name that will not fit on a small phone",
    ),
    Maneuver(type: ManeuverType.arrive, point: LatLng(27.6300, 85.5600), distanceFromStart: 1890, streetName: ""),
  ],
);

Future<void> _pumpSmall(WidgetTester tester, Widget child) async {
  tester.view
    ..physicalSize = const Size(320, 640)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MediaQuery(
      data: const MediaQueryData(
        size: Size(320, 640),
        textScaler: TextScaler.linear(1.5),
        padding: EdgeInsets.only(top: 24, bottom: 24),
      ),
      child: MaterialApp(home: child),
    ),
  );
  await tester.pump(const Duration(milliseconds: 100));
}

Future<AppServices> _services() async {
  final repository = AreaRepository(MemoryAreaStorage());
  return AppServices(
    style: await MapStyle.load(),
    repository: repository,
    openFreeMap: FakeOpenFreeMap().client,
    tracker: _NoLocation(),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel("plugins.flutter.io/path_provider"),
      (call) async => "/tmp/offline_map_test",
    );
  });

  testWidgets("map screen fits a small phone with large text", (tester) async {
    final AppServices? services = await tester.runAsync(_services);
    await _pumpSmall(tester, MapScreen(services: services!));
    expect(find.text("Search offline"), findsOneWidget);
    expect(find.text("Download this area"), findsOneWidget);
    expect(find.byTooltip("Offline areas"), findsOneWidget);
    expect(find.byTooltip("Show my location"), findsOneWidget);
    await tester.tap(find.text("© OpenStreetMap · OpenFreeMap"));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text("© OpenStreetMap contributors"), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets("map credits shrink to an info button after five seconds and still open", (tester) async {
    await _pumpSmall(tester, const Scaffold(body: Center(child: MapAttribution())));
    expect(find.text("© OpenStreetMap · OpenFreeMap"), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    expect(find.text("© OpenStreetMap · OpenFreeMap"), findsNothing);
    await tester.tap(find.byIcon(Icons.info_outline));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text("© OpenStreetMap contributors"), findsOneWidget);
  });

  testWidgets("route panel shows the plan and its actions without overflow", (tester) async {
    await _pumpSmall(
      tester,
      Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          child: RoutePanel(
            destinationName: "Kathmandu University Main Gate",
            startLabel: "From your location",
            mode: TravelMode.car,
            plan: _plan,
            error: null,
            isLoading: false,
            onModeChanged: (_) {},
            onStart: () {},
            onPreview: () {},
            onClose: () {},
          ),
        ),
      ),
    );
    expect(find.text("4 min · 1.9 km"), findsOneWidget);
    expect(find.text("Start"), findsOneWidget);
    expect(find.text("Preview"), findsOneWidget);
    expect(find.text("3 steps"), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets("route panel offers a download when a place is outside the areas", (tester) async {
    var isDownloadOpened = false;
    await _pumpSmall(
      tester,
      Scaffold(
        body: RoutePanel(
          destinationName: "Pokhara",
          startLabel: "From your location",
          mode: TravelMode.walk,
          plan: null,
          error: "The destination is outside your downloaded areas.",
          isLoading: false,
          onModeChanged: (_) {},
          onStart: () {},
          onPreview: () {},
          onClose: () {},
          onDownloadArea: () => isDownloadOpened = true,
        ),
      ),
    );
    await tester.tap(find.text("Download this area"));
    expect(isDownloadOpened, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets("navigation shows the next turn and what is left", (tester) async {
    final controller =
        NavigationController(planner: RoutePlanner(AreaRepository(MemoryAreaStorage())), tracker: _NoLocation())
          ..plan = _plan
          ..progress = NavigationProgress(
            snappedPoint: _plan.points.first,
            distanceTravelled: 300,
            distanceRemaining: 1590,
            distanceFromRoute: 2,
            nextManeuver: _plan.maneuvers[1],
            distanceToNextManeuver: 590,
            hasArrived: false,
          );
    await _pumpSmall(
      tester,
      Scaffold(
        body: Column(
          children: [
            NextTurnBanner(progress: controller.progress!),
            const Spacer(),
            NavigationStrip(controller: controller),
          ],
        ),
      ),
    );
    expect(find.text("590 m"), findsOneWidget);
    expect(find.textContaining("Turn left onto"), findsOneWidget);
    expect(find.textContaining("1.6 km"), findsOneWidget);
    expect(find.byTooltip("End navigation"), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets("search finds places by name, exact matches first", (tester) async {
    const near = LatLng(27.63, 85.55);
    final Future<List<Place>> places = Future.value(const [
      Place(name: "Banepa Bus Park", category: "bus_station", point: LatLng(27.632, 85.521)),
      Place(name: "Banepa", category: "town", point: LatLng(27.633, 85.522)),
      Place(name: "Dhulikhel Hospital", category: "hospital", point: LatLng(27.617, 85.555)),
    ]);
    await _pumpSmall(tester, SearchScreen(places: places, near: near));
    await tester.enterText(find.byType(TextField), "banepa");
    await tester.pump();
    final List<String?> titles = tester
        .widgetList<ListTile>(find.byType(ListTile))
        .map((tile) => (tile.title! as Text).data)
        .toList();
    expect(titles, ["Banepa", "Banepa Bus Park"]);
    expect(tester.takeException(), isNull);
  });

  testWidgets("search explains it needs a downloaded area", (tester) async {
    await _pumpSmall(tester, SearchScreen(places: Future.value(const []), near: const LatLng(0, 0)));
    expect(find.text("Download an area to search it offline."), findsOneWidget);
  });

  testWidgets("areas screen lists areas and explains an empty list", (tester) async {
    final AppServices? services = await tester.runAsync(_services);
    await _pumpSmall(tester, AreasScreen(services: services!, mapCenter: const LatLng(27.63, 85.55), mapZoom: 13));
    expect(find.text("No offline areas yet"), findsOneWidget);

    await tester.runAsync(
      () => services.repository.add(
        MapArea(
          id: "banepa",
          name: "Banepa and Dhulikhel with a long name",
          south: 27.6,
          west: 85.5,
          north: 27.65,
          east: 85.56,
          downloadedAt: DateTime(2026, 12, 11),
          tileCount: 1240,
          sizeInBytes: 18400000,
        ),
      ),
    );
    await tester.pump();
    expect(find.textContaining("18.4 MB"), findsOneWidget);
    expect(find.byTooltip("Options for Banepa and Dhulikhel with a long name"), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
