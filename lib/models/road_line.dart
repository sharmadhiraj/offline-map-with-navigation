import 'dart:convert';
import 'dart:typed_data';

enum RoadClass {
  motorway,
  trunk,
  primary,
  secondary,
  tertiary,
  minor,
  service,
  track,
  pedestrian,
  cycleway,
  footway,
  steps;

  static RoadClass? fromTile(String? roadClass, String? subclass) {
    final String? base = roadClass?.replaceAll("_construction", "");
    if (roadClass != base) return null;
    if (base == "path") {
      return switch (subclass) {
        "cycleway" => cycleway,
        "steps" => steps,
        "pedestrian" => pedestrian,
        _ => footway,
      };
    }
    if (base == "busway") return service;
    return values.where((value) => value.name == base).firstOrNull;
  }
}

abstract final class RoadFlags {
  static const oneWay = 1;
  static const oneWayReversed = 2;
  static const noAccess = 4;
  static const bridgeOrTunnel = 8;
  static const ramp = 16;
  static const bicycleAllowed = 32;
  static const bicycleForbidden = 64;
  static const footAllowed = 128;
  static const footForbidden = 256;
  static const againstLineDirection = 512;
}

class RoadLine {
  const RoadLine({required this.roadClass, required this.flags, required this.name, required this.points});

  final RoadClass roadClass;
  final int flags;
  final String name;

  /// World coordinates at zoom 14 with a 4096 extent, as x, y pairs.
  final Int32List points;

  int get pointCount => points.length ~/ 2;

  bool hasFlag(int flag) => flags & flag != 0;

  static Uint8List encodeList(List<RoadLine> lines) {
    final names = <String, int>{};
    for (final line in lines) {
      names.putIfAbsent(line.name, () => names.length);
    }
    final Uint8List namesBytes = utf8.encode(jsonEncode(names.keys.toList()));
    int size = 8 + namesBytes.length;
    for (final line in lines) {
      size += 12 + line.points.length * 4;
    }
    final data = ByteData(size)
      ..setUint32(0, namesBytes.length)
      ..setUint32(4, lines.length);
    final Uint8List bytes = data.buffer.asUint8List()..setRange(8, 8 + namesBytes.length, namesBytes);
    int offset = 8 + namesBytes.length;
    for (final line in lines) {
      data
        ..setUint8(offset, line.roadClass.index)
        ..setUint16(offset + 2, line.flags)
        ..setUint32(offset + 4, names[line.name]!)
        ..setUint32(offset + 8, line.points.length);
      offset += 12;
      for (final int value in line.points) {
        data.setInt32(offset, value);
        offset += 4;
      }
    }
    return bytes;
  }

  static List<RoadLine> decodeList(Uint8List bytes) {
    final data = ByteData.sublistView(bytes);
    final int namesLength = data.getUint32(0);
    final int lineCount = data.getUint32(4);
    final List<String> names = (jsonDecode(utf8.decode(bytes.sublist(8, 8 + namesLength))) as List<dynamic>)
        .cast<String>();
    int offset = 8 + namesLength;
    final lines = <RoadLine>[];
    for (var index = 0; index < lineCount; index++) {
      final int valueCount = data.getUint32(offset + 8);
      final points = Int32List(valueCount);
      for (var value = 0; value < valueCount; value++) {
        points[value] = data.getInt32(offset + 12 + value * 4);
      }
      lines.add(
        RoadLine(
          roadClass: RoadClass.values[data.getUint8(offset)],
          flags: data.getUint16(offset + 2),
          name: names[data.getUint32(offset + 4)],
          points: points,
        ),
      );
      offset += 12 + valueCount * 4;
    }
    return lines;
  }
}
