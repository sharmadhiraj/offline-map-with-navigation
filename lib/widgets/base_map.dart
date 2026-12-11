import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:offline_map_with_navigation/data/app_services.dart';
import 'package:offline_map_with_navigation/data/map_style.dart';
import 'package:offline_map_with_navigation/widgets/map_attribution.dart';
import 'package:vector_map_tiles/vector_map_tiles.dart';

/// The vector map with its required attribution, shared by every screen that shows a map.
class BaseMap extends StatelessWidget {
  const BaseMap({
    required this.services,
    required this.controller,
    this.initialCenter = const LatLng(27.7172, 85.3240),
    this.initialZoom = 13,
    this.onLongPress,
    this.onMapEvent,
    this.children = const [],
    super.key,
  });

  final AppServices services;
  final MapController controller;
  final LatLng initialCenter;
  final double initialZoom;
  final void Function(LatLng point)? onLongPress;
  final void Function(MapEvent event)? onMapEvent;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return FlutterMap(
      mapController: controller,
      options: MapOptions(
        initialCenter: initialCenter,
        initialZoom: initialZoom,
        minZoom: 2,
        maxZoom: 19,
        backgroundColor: const Color(0xFFF8F4F0),
        backgroundGridOptions: null,
        interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
        onLongPress: onLongPress == null ? null : (_, point) => onLongPress!(point),
        onMapEvent: onMapEvent,
      ),
      children: [
        VectorTileLayer(
          theme: services.style.theme,
          sprites: services.style.sprites,
          tileProviders: TileProviders({MapStyle.sourceName: services.tileProvider}),
          maximumZoom: 19,
        ),
        ...children,
        _buildAttribution(context),
      ],
    );
  }

  Widget _buildAttribution(BuildContext context) {
    final EdgeInsets insets = MediaQuery.paddingOf(context);
    return Align(
      alignment: Alignment.bottomLeft,
      child: Padding(
        padding: EdgeInsets.only(left: insets.left + 8, bottom: insets.bottom + 8),
        child: const MapAttribution(),
      ),
    );
  }
}
