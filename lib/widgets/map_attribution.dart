import 'dart:async';

import 'package:flutter_map/flutter_map.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// Map credits that show in full, then shrink to an info button after five seconds or the first map move, as the
/// OpenStreetMap attribution guidelines allow. The info button opens the full credits.
class MapAttribution extends StatefulWidget {
  const MapAttribution({super.key});

  static final _sources = [
    ("OpenStreetMap contributors", "Map data, ODbL", Uri.parse("https://www.openstreetmap.org/copyright")),
    ("OpenMapTiles", "Tile schema", Uri.parse("https://openmaptiles.org/")),
    ("OpenFreeMap", "Free map tiles", Uri.parse("https://openfreemap.org/")),
  ];

  @override
  State<MapAttribution> createState() => _MapAttributionState();
}

class _MapAttributionState extends State<MapAttribution> {
  static const _visibleTime = Duration(seconds: 5);

  static const _userGestures = {
    MapEventSource.dragStart,
    MapEventSource.multiFingerGestureStart,
    MapEventSource.doubleTap,
    MapEventSource.scrollWheel,
  };

  late final Timer _collapseTimer;
  StreamSubscription<MapEvent>? _mapEvents;
  bool _isCollapsed = false;

  @override
  void initState() {
    super.initState();
    _collapseTimer = Timer(_visibleTime, _collapse);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _mapEvents ??= MapController.maybeOf(context)?.mapEventStream.listen((event) {
      if (_userGestures.contains(event.source)) _collapse();
    });
  }

  @override
  void dispose() {
    _collapseTimer.cancel();
    unawaited(_mapEvents?.cancel());
    super.dispose();
  }

  void _collapse() {
    if (!_isCollapsed && mounted) setState(() => _isCollapsed = true);
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: "Map credits",
      excludeSemantics: true,
      child: Material(
        color: colors.surface.withValues(alpha: 0.85),
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _showSources(context),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 250),
            child: _isCollapsed ? _buildInfoIcon(colors) : _buildCredits(colors),
          ),
        ),
      ),
    );
  }

  Widget _buildInfoIcon(ColorScheme colors) {
    return Padding(
      padding: const EdgeInsets.all(4),
      child: Icon(Icons.info_outline, size: 16, color: colors.onSurfaceVariant),
    );
  }

  Widget _buildCredits(ColorScheme colors) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      child: Text(
        "© OpenStreetMap · OpenFreeMap",
        style: Theme.of(context).textTheme.labelSmall?.copyWith(color: colors.onSurfaceVariant, fontSize: 10),
      ),
    );
  }

  void _showSources(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text("Map credits", style: Theme.of(context).textTheme.titleMedium),
            ),
            for (final (name, role, uri) in MapAttribution._sources)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                title: Text("© $name"),
                subtitle: Text(role),
                trailing: const Icon(Icons.open_in_new, size: 18),
                onTap: () => launchUrl(uri),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}
