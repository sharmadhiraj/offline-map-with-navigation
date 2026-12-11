import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:offline_map_with_navigation/data/area_repository.dart';
import 'package:offline_map_with_navigation/data/open_free_map.dart';
import 'package:offline_map_with_navigation/data/tile_features.dart';
import 'package:offline_map_with_navigation/models/map_area.dart';
import 'package:offline_map_with_navigation/models/road_line.dart';
import 'package:offline_map_with_navigation/models/tile_coordinate.dart';

class AreaDownloadEstimate {
  const AreaDownloadEstimate({required this.tileCount, required this.estimatedBytes});

  final int tileCount;

  /// Measured from a few sample tiles, null when they could not be fetched.
  final int? estimatedBytes;

  bool get hasTooManyTiles => tileCount > OpenFreeMap.maxTilesPerDownload;

  bool get isTooLarge => (estimatedBytes ?? 0) > OpenFreeMap.maxBytesPerDownload;

  bool get canDownload => estimatedBytes != null && !hasTooManyTiles && !isTooLarge;
}

class AreaDownloader {
  AreaDownloader({required this.repository, required this.openFreeMap});

  static const _sampleCount = 5;

  /// Lower zoom tiles add about this share on top of the zoom 14 tiles.
  static const _lowerZoomShare = 1.15;

  final AreaRepository repository;
  final OpenFreeMap openFreeMap;
  final Map<TileCoordinate, Uint8List> _sampledTiles = {};

  Future<AreaDownloadEstimate> estimate(LatLngBounds bounds) async {
    final int tileCount = TileCoordinate.countCovering(bounds);
    if (tileCount > OpenFreeMap.maxTilesPerDownload) {
      return AreaDownloadEstimate(tileCount: tileCount, estimatedBytes: null);
    }
    final TileRange range = TileCoordinate.rangeAt(bounds, TileCoordinate.maxZoom);
    try {
      final List<Uint8List> samples = await Future.wait(_sampleTiles(range).map(_sampleTile));
      final double averageBytes = samples.fold(0, (sum, bytes) => sum + bytes.length) / samples.length;
      return AreaDownloadEstimate(
        tileCount: tileCount,
        estimatedBytes: (averageBytes * range.length * _lowerZoomShare).round(),
      );
    } on Exception {
      return AreaDownloadEstimate(tileCount: tileCount, estimatedBytes: null);
    }
  }

  Iterable<TileCoordinate> _sampleTiles(TileRange range) {
    final int width = range.maxX - range.minX;
    final int height = range.maxY - range.minY;
    final Iterable<(double, double)> spots = [
      (0.5, 0.5),
      (0.25, 0.25),
      (0.75, 0.25),
      (0.25, 0.75),
      (0.75, 0.75),
    ].take(_sampleCount);
    return {
      for (final (dx, dy) in spots)
        TileCoordinate(range.zoom, range.minX + (width * dx).round(), range.minY + (height * dy).round()),
    };
  }

  Future<Uint8List> _sampleTile(TileCoordinate tile) async {
    return _sampledTiles[tile] ??= await openFreeMap.fetchTile(tile);
  }

  AreaDownload start({required String name, required LatLngBounds bounds, MapArea? replacing}) {
    final download = AreaDownload._(
      id: DateTime.now().microsecondsSinceEpoch.toRadixString(36),
      name: name,
      bounds: bounds,
      replacing: replacing,
    );
    unawaited(_run(download));
    return download;
  }

  Future<void> _run(AreaDownload download) async {
    final List<TileCoordinate> tiles = TileCoordinate.covering(download.bounds);
    download._totalTiles = tiles.length;
    final routingTiles = <(TileCoordinate, Uint8List)>[];
    final Iterator<TileCoordinate> queue = tiles.iterator;
    try {
      Future<void> worker() async {
        while (download.status == AreaDownloadStatus.downloading && queue.moveNext()) {
          final TileCoordinate tile = queue.current;
          final Uint8List bytes = await _fetchWithRetry(tile);
          if (download.status != AreaDownloadStatus.downloading) return;
          if (bytes.isNotEmpty) await repository.storage.write(AreaRepository.tilePath(download.id, tile), bytes);
          if (tile.isRoutingZoom && bytes.isNotEmpty) routingTiles.add((tile, bytes));
          download._addTile(bytes.length);
        }
      }

      await Future.wait(List.generate(OpenFreeMap.maxParallelRequests, (_) => worker()));
      if (download.status != AreaDownloadStatus.downloading) return await _discard(download);
      download._setStatus(AreaDownloadStatus.processing);
      final (Uint8List roads, Uint8List places) = await compute(_extractFeatures, routingTiles);
      await repository.storage.write(AreaRepository.roadsPath(download.id), roads);
      await repository.storage.write(AreaRepository.placesPath(download.id), places);
      await repository.add(
        MapArea(
          id: download.id,
          name: download.name,
          south: download.bounds.south,
          west: download.bounds.west,
          north: download.bounds.north,
          east: download.bounds.east,
          downloadedAt: DateTime.now(),
          tileCount: tiles.length,
          sizeInBytes: download.downloadedBytes,
        ),
      );
      final MapArea? replacing = download.replacing;
      if (replacing != null) await repository.delete(replacing);
      download._setStatus(AreaDownloadStatus.done);
    } on Exception catch (error) {
      if (download.status != AreaDownloadStatus.failed) download._fail("Download stopped: ${_describe(error)}");
      await _discard(download);
    }
  }

  Future<void> _discard(AreaDownload download) => repository.storage.deleteFolder("areas/${download.id}");

  Future<Uint8List> _fetchWithRetry(TileCoordinate tile) async {
    final Uint8List? sampled = _sampledTiles.remove(tile);
    if (sampled != null) return sampled;
    for (var attempt = 1; ; attempt++) {
      try {
        return await openFreeMap.fetchTile(tile);
      } on Exception {
        if (attempt == 3) rethrow;
        await Future<void>.delayed(Duration(seconds: attempt));
      }
    }
  }

  static String _describe(Exception error) {
    final text = error.toString();
    return text.contains("SocketException") || text.contains("ClientException") ? "no internet connection." : text;
  }
}

Future<(Uint8List, Uint8List)> _extractFeatures(List<(TileCoordinate, Uint8List)> tiles) async {
  final TileFeatures features = await TileFeatures.extractAll(tiles);
  final String places = jsonEncode([for (final place in features.places) place.toJson()]);
  return (RoadLine.encodeList(features.roads), Uint8List.fromList(utf8.encode(places)));
}

enum AreaDownloadStatus { downloading, processing, done, failed, cancelled }

class AreaDownload extends ChangeNotifier {
  AreaDownload._({required this.id, required this.name, required this.bounds, required this.replacing});

  final String id;
  final String name;
  final LatLngBounds bounds;
  final MapArea? replacing;

  AreaDownloadStatus status = AreaDownloadStatus.downloading;
  int downloadedBytes = 0;
  int completedTiles = 0;
  int _totalTiles = 1;
  String? errorMessage;

  double get progress => completedTiles / _totalTiles;

  bool get isFinished => status != AreaDownloadStatus.downloading && status != AreaDownloadStatus.processing;

  void cancel() {
    if (status == AreaDownloadStatus.downloading) _setStatus(AreaDownloadStatus.cancelled);
  }

  void _addTile(int bytes) {
    downloadedBytes += bytes;
    completedTiles++;
    if (downloadedBytes > OpenFreeMap.maxBytesPerDownload) {
      _fail("This area is larger than 50 MB. Choose a smaller area.");
      return;
    }
    notifyListeners();
  }

  void _fail(String message) {
    errorMessage = message;
    _setStatus(AreaDownloadStatus.failed);
  }

  void _setStatus(AreaDownloadStatus value) {
    status = value;
    notifyListeners();
  }
}
