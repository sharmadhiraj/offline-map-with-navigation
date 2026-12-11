import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:offline_map_with_navigation/data/area_repository.dart';
import 'package:offline_map_with_navigation/data/open_free_map.dart';
import 'package:offline_map_with_navigation/models/tile_coordinate.dart';
import 'package:vector_map_tiles/vector_map_tiles.dart';
import 'package:vector_tile_renderer/vector_tile_renderer.dart' as renderer;

/// The bundled OSM Liberty style (via OpenFreeMap), so the map draws offline with no style download.
class MapStyle {
  const MapStyle({required this.theme, required this.sprites});

  static const sourceName = "openmaptiles";

  final renderer.Theme theme;
  final SpriteStyle sprites;

  static Future<MapStyle> load() async {
    final styleJson = jsonDecode(await rootBundle.loadString("assets/map/style.json")) as Map<String, dynamic>;
    final spriteJson = jsonDecode(await rootBundle.loadString("assets/map/sprites.json")) as Map<String, dynamic>;
    return MapStyle(
      theme: renderer.ThemeReader().read(styleJson),
      sprites: SpriteStyle(
        atlasProvider: () async => (await rootBundle.load("assets/map/sprites.png")).buffer.asUint8List(),
        index: renderer.SpriteIndexReader().read(spriteJson),
      ),
    );
  }
}

/// Serves tiles from downloaded areas first, then from OpenFreeMap when online.
class AreaTileProvider extends VectorTileProvider {
  AreaTileProvider({required this.repository, required this.openFreeMap});

  final AreaRepository repository;
  final OpenFreeMap openFreeMap;

  @override
  int get maximumZoom => TileCoordinate.maxZoom;

  @override
  int get minimumZoom => 0;

  @override
  TileOffset get tileOffset => TileOffset.DEFAULT;

  @override
  Future<Uint8List> provide(TileIdentity tile) async {
    final coordinate = TileCoordinate(tile.z, tile.x, tile.y);
    final Uint8List? local = await repository.readTile(coordinate);
    if (local != null) return local;
    try {
      return await openFreeMap.fetchTile(coordinate);
    } on Exception catch (error) {
      throw ProviderException(message: "$error", retryable: Retryable.none);
    }
  }
}
