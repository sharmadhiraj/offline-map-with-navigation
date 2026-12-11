import 'package:material_ui/material_ui.dart';
import 'package:offline_map_with_navigation/models/map_area.dart';

/// Search field, offline areas button and whether the place in view works offline.
class MapTopBar extends StatelessWidget {
  const MapTopBar({
    required this.areaInView,
    required this.onSearch,
    required this.onAreas,
    required this.onDownloadHere,
    super.key,
  });

  final MapArea? areaInView;
  final VoidCallback onSearch;
  final VoidCallback onAreas;
  final VoidCallback onDownloadHere;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: _buildSearchField(context)),
            const SizedBox(width: 8),
            IconButton.filledTonal(
              onPressed: onAreas,
              tooltip: "Offline areas",
              iconSize: 28,
              icon: const Icon(Icons.download_for_offline_outlined),
            ),
          ],
        ),
        const SizedBox(height: 8),
        _buildOfflineChip(context),
      ],
    );
  }

  Widget _buildSearchField(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: "Search places offline",
      excludeSemantics: true,
      child: Material(
        color: colors.surface,
        elevation: 3,
        borderRadius: BorderRadius.circular(28),
        child: InkWell(
          onTap: onSearch,
          borderRadius: BorderRadius.circular(28),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                Icon(Icons.search, color: colors.onSurfaceVariant),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    "Search offline",
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: colors.onSurfaceVariant),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildOfflineChip(BuildContext context) {
    final MapArea? area = areaInView;
    if (area != null) {
      return Chip(
        avatar: const Icon(Icons.offline_pin, size: 18),
        label: Text("Offline ready · ${area.name}", maxLines: 1, overflow: TextOverflow.ellipsis),
      );
    }
    return ActionChip(
      avatar: const Icon(Icons.download, size: 18),
      label: const Text("Download this area"),
      tooltip: "Download the area in view for offline use",
      onPressed: onDownloadHere,
    );
  }
}
