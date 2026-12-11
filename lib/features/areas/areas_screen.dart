import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:offline_map_with_navigation/data/app_services.dart';
import 'package:offline_map_with_navigation/features/download/download_area_screen.dart';
import 'package:offline_map_with_navigation/models/map_area.dart';
import 'package:offline_map_with_navigation/widgets/travel_text.dart';

/// Downloaded areas: show one on the map, update it, delete it, or download a new one.
class AreasScreen extends StatelessWidget {
  const AreasScreen({required this.services, required this.mapCenter, required this.mapZoom, super.key});

  final AppServices services;
  final LatLng mapCenter;
  final double mapZoom;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Offline areas")),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openDownload(context),
        icon: const Icon(Icons.add),
        label: const Text("Download area"),
      ),
      body: ListenableBuilder(
        listenable: services.repository,
        builder: (context, _) {
          final List<MapArea> areas = services.repository.areas;
          if (areas.isEmpty) return _buildEmpty(context);
          return ListView.separated(
            padding: EdgeInsets.only(top: 8, bottom: MediaQuery.paddingOf(context).bottom + 96),
            itemCount: areas.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, index) => _buildArea(context, areas[index]),
          );
        },
      ),
    );
  }

  Widget _buildEmpty(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.download_for_offline_outlined, size: 56, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: 16),
            Text("No offline areas yet", style: textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(
              "Download the area you need. Its map, places and roads then work with no internet.",
              textAlign: TextAlign.center,
              style: textTheme.bodyLarge,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildArea(BuildContext context, MapArea area) {
    final String date = MaterialLocalizations.of(context).formatMediumDate(area.downloadedAt);
    return ListTile(
      leading: const Icon(Icons.map_outlined),
      title: Text(area.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text("${formatBytes(area.sizeInBytes)} · $date", maxLines: 1, overflow: TextOverflow.ellipsis),
      onTap: () => Navigator.pop(context, area),
      trailing: IconButton(
        tooltip: "Options for ${area.name}",
        icon: const Icon(Icons.more_vert),
        onPressed: () => _showOptions(context, area),
      ),
    );
  }

  Future<void> _showOptions(BuildContext context, MapArea area) async {
    final _AreaAction? action = await showModalBottomSheet<_AreaAction>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.refresh),
              title: const Text("Update"),
              subtitle: const Text("Download the latest map for this area"),
              onTap: () => Navigator.pop(context, _AreaAction.update),
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: const Text("Delete"),
              subtitle: Text("Frees ${formatBytes(area.sizeInBytes)}"),
              onTap: () => Navigator.pop(context, _AreaAction.delete),
            ),
          ],
        ),
      ),
    );
    if (!context.mounted) return;
    switch (action) {
      case _AreaAction.update:
        await _openDownload(context, replacing: area);
      case _AreaAction.delete:
        await services.repository.delete(area);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("${area.name} deleted.")));
        }
      case null:
        return;
    }
  }

  Future<void> _openDownload(BuildContext context, {MapArea? replacing}) {
    return Navigator.push(
      context,
      MaterialPageRoute<bool>(
        builder: (_) => DownloadAreaScreen(
          services: services,
          initialCenter: replacing?.bounds.center ?? mapCenter,
          initialZoom: mapZoom,
          replacing: replacing,
        ),
      ),
    );
  }
}

enum _AreaAction { update, delete }
