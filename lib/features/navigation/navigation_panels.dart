import 'package:material_ui/material_ui.dart';
import 'package:offline_map_with_navigation/data/route_follower.dart';
import 'package:offline_map_with_navigation/features/navigation/navigation_controller.dart';
import 'package:offline_map_with_navigation/models/maneuver.dart';
import 'package:offline_map_with_navigation/models/route_plan.dart';
import 'package:offline_map_with_navigation/widgets/travel_text.dart';

/// The next turn, shown at the top while navigating.
class NextTurnBanner extends StatelessWidget {
  const NextTurnBanner({required this.progress, super.key});

  final NavigationProgress progress;

  String get _distanceText => progress.hasArrived ? "Arrived" : formatDistance(progress.distanceToNextManeuver);

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    final Maneuver maneuver = progress.nextManeuver;
    return Semantics(
      liveRegion: true,
      label: progress.hasArrived ? "You have arrived" : "In $_distanceText, ${maneuver.instruction}",
      child: Align(
        alignment: Alignment.topCenter,
        child: Material(
          color: colors.primary,
          elevation: 4,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(maneuver.type.icon, size: 40, color: colors.onPrimary),
                const SizedBox(width: 16),
                Expanded(child: _buildText(context, maneuver)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildText(BuildContext context, Maneuver maneuver) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _distanceText,
          style: textTheme.headlineSmall?.copyWith(color: colors.onPrimary, fontWeight: FontWeight.bold),
        ),
        Text(
          maneuver.instruction,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: textTheme.titleMedium?.copyWith(color: colors.onPrimary),
        ),
      ],
    );
  }
}

/// Distance left, arrival time, progress and the end button, at the bottom while navigating.
class NavigationStrip extends StatelessWidget {
  const NavigationStrip({required this.controller, super.key});

  final NavigationController controller;

  @override
  Widget build(BuildContext context) {
    final NavigationProgress? progress = controller.progress;
    final RoutePlan? plan = controller.plan;
    if (progress == null || plan == null) return const SizedBox.shrink();
    final double total = progress.distanceTravelled + progress.distanceRemaining;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(child: _buildSummary(context, progress)),
              IconButton.filledTonal(
                onPressed: controller.stop,
                tooltip: "End navigation",
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          const SizedBox(height: 8),
          LinearProgressIndicator(
            value: total == 0 ? 1 : progress.distanceTravelled / total,
            borderRadius: BorderRadius.circular(4),
            semanticsLabel: "Route progress",
          ),
        ],
      ),
    );
  }

  Widget _buildSummary(BuildContext context, NavigationProgress progress) {
    final TextTheme textTheme = Theme.of(context).textTheme;
    final String? message = controller.isRerouting ? "Finding a new route..." : controller.message;
    final DateTime arrival = DateTime.now().add(Duration(seconds: controller.secondsRemaining.round()));
    final String arrivalText = MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(arrival));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          message ?? "${formatDuration(controller.secondsRemaining)} · ${formatDistance(progress.distanceRemaining)}",
          style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        Text(
          controller.isPreview ? "Preview · arrive at $arrivalText" : "Arrive at $arrivalText",
          style: textTheme.bodyMedium,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}
