import 'dart:async';

import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:offline_map_with_navigation/data/area_downloader.dart';
import 'package:offline_map_with_navigation/data/area_repository.dart';
import 'package:offline_map_with_navigation/data/area_storage.dart';
import 'package:offline_map_with_navigation/data/route_planner.dart';
import 'package:offline_map_with_navigation/models/map_area.dart';
import 'package:offline_map_with_navigation/models/route_plan.dart';
import 'package:offline_map_with_navigation/models/tile_coordinate.dart';
import 'package:offline_map_with_navigation/models/travel_mode.dart';

import 'support/fixtures.dart';

Future<AreaDownload> _finish(AreaDownload download) async {
  if (download.isFinished) return download;
  final finished = Completer<void>();
  void listener() {
    if (download.isFinished && !finished.isCompleted) finished.complete();
  }

  download.addListener(listener);
  await finished.future.timeout(const Duration(seconds: 30));
  download.removeListener(listener);
  return download;
}

void main() {
  late FakeOpenFreeMap server;
  late AreaRepository repository;
  late AreaDownloader downloader;

  setUp(() {
    server = FakeOpenFreeMap();
    repository = AreaRepository(MemoryAreaStorage());
    downloader = AreaDownloader(repository: repository, openFreeMap: server.client);
  });

  test("estimates from a few sampled tiles and reuses them in the download", () async {
    final AreaDownloadEstimate estimate = await downloader.estimate(fixtureBounds);
    expect(estimate.tileCount, TileCoordinate.countCovering(fixtureBounds));
    expect(estimate.estimatedBytes, greaterThan(0));
    expect(estimate.canDownload, isTrue);
    final int sampleRequests = server.requests.length;

    await _finish(downloader.start(name: "Banepa", bounds: fixtureBounds));
    final int tileRequests = server.requests.where((uri) => uri.path.endsWith(".pbf")).length;
    expect(tileRequests, estimate.tileCount);
    expect(server.requests.length, lessThan(sampleRequests + estimate.tileCount + 2));
  });

  test("refuses areas over the OpenFreeMap tile limit without fetching", () async {
    final country = LatLngBounds(const LatLng(26.3, 80), const LatLng(30.5, 88.2));
    final AreaDownloadEstimate estimate = await downloader.estimate(country);
    expect(estimate.hasTooManyTiles, isTrue);
    expect(estimate.canDownload, isFalse);
    expect(server.requests, isEmpty);
  });

  test("downloads an area that then serves tiles, places and routes offline", () async {
    final AreaDownload download = await _finish(downloader.start(name: "Banepa", bounds: fixtureBounds));
    expect(download.status, AreaDownloadStatus.done);
    expect(download.progress, 1);

    final MapArea area = repository.areas.single;
    expect(area.name, "Banepa");
    expect(area.tileCount, TileCoordinate.countCovering(fixtureBounds));
    expect(await repository.readTile(fixtureTiles[1]), isNotNull);
    expect(await repository.readTile(const TileCoordinate(14, 1, 1)), isNull);
    expect((await repository.places()).where((place) => place.category == "street"), isNotEmpty);

    final planner = RoutePlanner(repository);
    final RoutePlan plan = await planner.plan(
      from: const LatLng(27.6380, 85.5480),
      to: const LatLng(27.6230, 85.5500),
      mode: TravelMode.walk,
    );
    expect(plan.distanceMeters, greaterThan(1500));
    expect(plan.maneuvers.last.instruction, "Arrive at your destination");
  });

  test("tells which end of a route is outside the downloaded areas", () async {
    await _finish(downloader.start(name: "Banepa", bounds: fixtureBounds));
    final planner = RoutePlanner(repository);
    await expectLater(
      planner.plan(from: const LatLng(27.7172, 85.3240), to: northPoint, mode: TravelMode.car),
      throwsA(isA<RoutePlanningException>().having((error) => error.message, "message", contains("start"))),
    );
    await expectLater(
      planner.plan(from: northPoint, to: const LatLng(27.7172, 85.3240), mode: TravelMode.car),
      throwsA(isA<RoutePlanningException>().having((error) => error.message, "message", contains("destination"))),
    );
  });

  test("stops a download that grows past 50 MB and keeps nothing", () async {
    final hugeTiles = FakeOpenFreeMap(otherTileBytes: 6 * 1000 * 1000);
    final hugeDownloader = AreaDownloader(repository: repository, openFreeMap: hugeTiles.client);
    final AreaDownload download = await _finish(hugeDownloader.start(name: "Too big", bounds: fixtureBounds));
    expect(download.status, AreaDownloadStatus.failed);
    expect(download.errorMessage, contains("50 MB"));
    expect(repository.areas, isEmpty);
    expect(await repository.storage.read(AreaRepository.tilePath(download.id, const TileCoordinate(0, 0, 0))), isNull);
  });

  test("cancelling keeps nothing", () async {
    final AreaDownload download = downloader.start(name: "Cancelled", bounds: fixtureBounds)..cancel();
    await _finish(download);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(download.status, AreaDownloadStatus.cancelled);
    expect(repository.areas, isEmpty);
  });

  test("updating an area replaces it, deleting removes its files", () async {
    await _finish(downloader.start(name: "Banepa", bounds: fixtureBounds));
    final MapArea first = repository.areas.single;
    await _finish(downloader.start(name: "Banepa", bounds: fixtureBounds, replacing: first));
    final MapArea updated = repository.areas.single;
    expect(updated.id, isNot(first.id));
    expect(await repository.storage.read(AreaRepository.roadsPath(first.id)), isNull);

    await repository.delete(updated);
    expect(repository.areas, isEmpty);
    expect(await repository.readTile(fixtureTiles[1]), isNull);
    expect(await repository.places(), isEmpty);
  });

  test("a saved area list loads back", () async {
    await _finish(downloader.start(name: "Banepa", bounds: fixtureBounds));
    final reopened = AreaRepository(repository.storage);
    await reopened.load();
    expect(reopened.areas.single.name, "Banepa");
    expect(reopened.areaAt(const LatLng(27.63, 85.55))?.name, "Banepa");
  });
}
