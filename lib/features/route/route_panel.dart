import 'package:material_ui/material_ui.dart';
import 'package:offline_map_with_navigation/models/maneuver.dart';
import 'package:offline_map_with_navigation/models/route_plan.dart';
import 'package:offline_map_with_navigation/models/travel_mode.dart';
import 'package:offline_map_with_navigation/widgets/travel_text.dart';

/// Destination, travel mode and the planned route, with start and preview.
class RoutePanel extends StatelessWidget {
  const RoutePanel({
    required this.destinationName,
    required this.startLabel,
    required this.mode,
    required this.plan,
    required this.error,
    required this.isLoading,
    required this.onModeChanged,
    required this.onStart,
    required this.onPreview,
    required this.onClose,
    this.onDownloadArea,
    super.key,
  });

  final String destinationName;
  final String startLabel;
  final TravelMode mode;
  final RoutePlan? plan;
  final String? error;
  final bool isLoading;
  final ValueChanged<TravelMode> onModeChanged;
  final VoidCallback onStart;
  final VoidCallback onPreview;
  final VoidCallback onClose;
  final VoidCallback? onDownloadArea;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildHeader(context),
          const SizedBox(height: 8),
          Padding(padding: const EdgeInsets.only(right: 8), child: _buildModes()),
          const SizedBox(height: 12),
          Padding(padding: const EdgeInsets.only(right: 8), child: _buildResult(context)),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(destinationName, style: textTheme.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
              Text(startLabel, style: textTheme.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
            ],
          ),
        ),
        IconButton(onPressed: onClose, tooltip: "Close directions", icon: const Icon(Icons.close)),
      ],
    );
  }

  Widget _buildModes() {
    return SegmentedButton<TravelMode>(
      segments: [
        for (final travelMode in TravelMode.values)
          ButtonSegment(value: travelMode, icon: Icon(travelMode.icon), tooltip: travelMode.label),
      ],
      selected: {mode},
      showSelectedIcon: false,
      onSelectionChanged: (selection) => onModeChanged(selection.first),
    );
  }

  Widget _buildResult(BuildContext context) {
    if (isLoading) return const LinearProgressIndicator(semanticsLabel: "Finding a route");
    final RoutePlan? route = plan;
    if (route == null) return _buildError(context);
    final TextTheme textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          "${formatDuration(route.durationSeconds)} · ${formatDistance(route.distanceMeters)}",
          style: textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(onPressed: onStart, icon: const Icon(Icons.navigation), label: const Text("Start")),
            OutlinedButton.icon(onPressed: onPreview, icon: const Icon(Icons.play_arrow), label: const Text("Preview")),
            TextButton.icon(
              onPressed: () => _showSteps(context, route),
              icon: const Icon(Icons.list),
              label: Text("${route.maneuvers.length} steps"),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildError(BuildContext context) {
    final VoidCallback? download = onDownloadArea;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(error ?? "No route found.", style: Theme.of(context).textTheme.bodyLarge),
        if (download != null) ...[
          const SizedBox(height: 8),
          FilledButton.tonalIcon(
            onPressed: download,
            icon: const Icon(Icons.download_for_offline_outlined),
            label: const Text("Download this area"),
          ),
        ],
      ],
    );
  }

  Future<void> _showSteps(BuildContext context, RoutePlan route) {
    return showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        maxChildSize: 0.95,
        builder: (context, scrollController) => ListView.builder(
          controller: scrollController,
          padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 16),
          itemCount: route.maneuvers.length,
          itemBuilder: (context, index) {
            final Maneuver maneuver = route.maneuvers[index];
            final Maneuver? next = index + 1 < route.maneuvers.length ? route.maneuvers[index + 1] : null;
            final double? legMeters = next == null ? null : next.distanceFromStart - maneuver.distanceFromStart;
            return ListTile(
              leading: Icon(maneuver.type.icon),
              title: Text(maneuver.instruction),
              trailing: legMeters == null ? null : Text(formatDistance(legMeters)),
            );
          },
        ),
      ),
    );
  }
}
