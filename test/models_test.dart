import 'dart:typed_data';

import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:offline_map_with_navigation/models/map_area.dart';
import 'package:offline_map_with_navigation/models/maneuver.dart';
import 'package:offline_map_with_navigation/models/place.dart';
import 'package:offline_map_with_navigation/models/road_line.dart';
import 'package:offline_map_with_navigation/models/tile_coordinate.dart';
import 'package:offline_map_with_navigation/models/travel_mode.dart';
import 'package:offline_map_with_navigation/widgets/travel_text.dart';

void main() {
  group("TileCoordinate", () {
    test("finds the tile that holds a point", () {
      expect(TileCoordinate.tileX(85.3240, 14), 12075);
      expect(TileCoordinate.tileY(27.7172, 14), 6878);
      expect(TileCoordinate.tileX(-180, 0), 0);
    });

    test("counts the same tiles it lists, every zoom down to 0", () {
      final bounds = LatLngBounds(const LatLng(27.60, 85.50), const LatLng(27.66, 85.58));
      final List<TileCoordinate> tiles = TileCoordinate.covering(bounds);
      expect(tiles.length, TileCoordinate.countCovering(bounds));
      expect(tiles.map((tile) => tile.z).toSet(), {for (var zoom = 0; zoom <= 14; zoom++) zoom});
      expect(tiles.where((tile) => tile.z == 0), [const TileCoordinate(0, 0, 0)]);
    });

    test("world points round trip to the same place", () {
      const point = LatLng(27.6312, 85.5213);
      final LatLng back = WorldPoint.fromLatLng(point).latLng;
      expect(back.latitude, closeTo(point.latitude, 1e-5));
      expect(back.longitude, closeTo(point.longitude, 1e-5));
    });
  });

  test("MapArea serves only tiles inside its bounds", () {
    final area = MapArea(
      id: "a",
      name: "Banepa",
      south: 27.62,
      west: 85.54,
      north: 27.64,
      east: 85.556,
      downloadedAt: DateTime(2026, 12, 11),
      tileCount: 10,
      sizeInBytes: 1000,
    );
    expect(area.hasTile(14, 12085, 6882), isTrue);
    expect(area.hasTile(14, 12000, 6882), isFalse);
    expect(area.hasTile(15, 24170, 13764), isFalse);
    expect(MapArea.parseList([area.toJson()]).single.name, "Banepa");
    expect(area.contains(const LatLng(27.63, 85.55)), isTrue);
  });

  test("Place round trips through json", () {
    const place = Place(name: "Banepa Bus Park", category: "bus_station", point: LatLng(27.6312345, 85.5213456));
    final Place back = Place.parseList([place.toJson()]).single;
    expect(back.name, place.name);
    expect(back.categoryLabel, "Bus station");
    expect(back.point.latitude, closeTo(27.631235, 1e-6));
  });

  test("RoadLine list encodes and decodes losslessly", () {
    final lines = [
      RoadLine(
        roadClass: RoadClass.primary,
        flags: RoadFlags.oneWay,
        name: "Araniko Highway",
        points: Int32List.fromList([1, 2, 3, 4]),
      ),
      RoadLine(roadClass: RoadClass.steps, flags: 0, name: "", points: Int32List.fromList([-5, 6, 7, 8, 9, 10])),
    ];
    final List<RoadLine> back = RoadLine.decodeList(RoadLine.encodeList(lines));
    expect(back.map((line) => line.name), ["Araniko Highway", ""]);
    expect(back.map((line) => line.roadClass), [RoadClass.primary, RoadClass.steps]);
    expect(back.first.hasFlag(RoadFlags.oneWay), isTrue);
    expect(back.last.points, [-5, 6, 7, 8, 9, 10]);
  });

  group("RoadClass.fromTile", () {
    test("maps OpenMapTiles classes and path subclasses", () {
      expect(RoadClass.fromTile("primary", null), RoadClass.primary);
      expect(RoadClass.fromTile("path", "steps"), RoadClass.steps);
      expect(RoadClass.fromTile("path", "cycleway"), RoadClass.cycleway);
      expect(RoadClass.fromTile("path", "bridleway"), RoadClass.footway);
    });

    test("skips roads under construction and non roads", () {
      expect(RoadClass.fromTile("primary_construction", null), isNull);
      expect(RoadClass.fromTile("rail", null), isNull);
      expect(RoadClass.fromTile("ferry", null), isNull);
    });
  });

  group("TravelMode", () {
    test("cars keep off footways and follow one way streets", () {
      expect(TravelMode.car.allows(RoadClass.footway, 0), isFalse);
      expect(TravelMode.car.allows(RoadClass.minor, RoadFlags.oneWay), isTrue);
      expect(TravelMode.car.allows(RoadClass.minor, RoadFlags.oneWay | RoadFlags.againstLineDirection), isFalse);
      expect(TravelMode.car.allows(RoadClass.minor, RoadFlags.oneWayReversed | RoadFlags.againstLineDirection), isTrue);
    });

    test("walking ignores one way streets but not motorways", () {
      expect(TravelMode.walk.allows(RoadClass.minor, RoadFlags.oneWay | RoadFlags.againstLineDirection), isTrue);
      expect(TravelMode.walk.allows(RoadClass.motorway, 0), isFalse);
      expect(TravelMode.walk.allows(RoadClass.steps, 0), isTrue);
      expect(TravelMode.bike.allows(RoadClass.steps, 0), isFalse);
    });

    test("nobody uses a road with no access", () {
      for (final TravelMode mode in TravelMode.values) {
        expect(mode.allows(RoadClass.minor, RoadFlags.noAccess), isFalse);
      }
    });
  });

  test("ManeuverType reads turn angles", () {
    expect(ManeuverType.fromTurnAngle(5), ManeuverType.straight);
    expect(ManeuverType.fromTurnAngle(45), ManeuverType.slightRight);
    expect(ManeuverType.fromTurnAngle(-90), ManeuverType.left);
    expect(ManeuverType.fromTurnAngle(150), ManeuverType.sharpRight);
    expect(ManeuverType.fromTurnAngle(-178), ManeuverType.uTurn);
  });

  test("travel text formats distances, durations, sizes and counts", () {
    expect(formatDistance(83), "80 m");
    expect(formatDistance(3923), "3.9 km");
    expect(formatDistance(23500), "24 km");
    expect(formatDuration(30), "1 min");
    expect(formatDuration(3700), "1 h 2 min");
    expect(formatBytes(1500), "2 KB");
    expect(formatBytes(18400000), "18.4 MB");
    expect(formatCount(1240), "1,240");
    expect(formatCount(999), "999");
  });
}
