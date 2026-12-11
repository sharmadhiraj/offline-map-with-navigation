import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:offline_map_with_navigation/models/tile_coordinate.dart';

/// Free OpenStreetMap vector tiles from OpenFreeMap (no key). Downloads must stay within
/// 3,000 tiles and 50 MB each, with at most 4 parallel requests and an app User-Agent.
class OpenFreeMap {
  OpenFreeMap({http.Client? client}) : _client = client ?? http.Client();

  static const maxTilesPerDownload = 3000;
  static const maxBytesPerDownload = 50 * 1000 * 1000;
  static const maxParallelRequests = 4;
  static const userAgent =
      "OfflineMapWithNavigation/2.0 (+https://github.com/sharmadhiraj/offline-map-with-navigation)";
  static final tileJsonUri = Uri.parse("https://tiles.openfreemap.org/planet");

  final http.Client _client;
  Future<String>? _tileUrlTemplate;

  Map<String, String> get _headers => kIsWeb ? const {} : const {"User-Agent": userAgent};

  Future<String> _readTileUrlTemplate() async {
    final http.Response response = await _client.get(tileJsonUri, headers: _headers);
    if (response.statusCode != 200) throw http.ClientException("Tile index returned ${response.statusCode}");
    final tileJson = jsonDecode(response.body) as Map<String, dynamic>;
    return (tileJson["tiles"] as List<dynamic>).first as String;
  }

  Future<Uint8List> fetchTile(TileCoordinate tile) async {
    final String template = await (_tileUrlTemplate ??= _readTileUrlTemplate().catchError((Object error) {
      _tileUrlTemplate = null;
      throw error;
    }));
    final String url = template
        .replaceAll("{z}", "${tile.z}")
        .replaceAll("{x}", "${tile.x}")
        .replaceAll("{y}", "${tile.y}");
    final http.Response response = await _client.get(Uri.parse(url), headers: _headers);
    if (response.statusCode == 204 || response.statusCode == 404) return Uint8List(0);
    if (response.statusCode != 200) throw http.ClientException("Tile $tile returned ${response.statusCode}");
    return response.bodyBytes;
  }
}
