import 'dart:async';

import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:material_ui/material_ui.dart';
import 'package:offline_map_with_navigation/data/app_services.dart';
import 'package:offline_map_with_navigation/data/area_downloader.dart';
import 'package:offline_map_with_navigation/data/open_free_map.dart';
import 'package:offline_map_with_navigation/models/map_area.dart';
import 'package:offline_map_with_navigation/widgets/base_map.dart';
import 'package:offline_map_with_navigation/widgets/travel_text.dart';

/// Pick the area inside the frame, see its size, and download it.
class DownloadAreaScreen extends StatefulWidget {
  const DownloadAreaScreen({
    required this.services,
    required this.initialCenter,
    required this.initialZoom,
    this.replacing,
    super.key,
  });

  final AppServices services;
  final LatLng initialCenter;
  final double initialZoom;
  final MapArea? replacing;

  @override
  State<DownloadAreaScreen> createState() => _DownloadAreaScreenState();
}

class _DownloadAreaScreenState extends State<DownloadAreaScreen> {
  /// Leaves room under the frame for the map credits.
  static const _frameInsets = EdgeInsets.fromLTRB(24, 24, 24, 40);

  final MapController _mapController = MapController();
  late final TextEditingController _nameController = TextEditingController(
    text: widget.replacing?.name ?? "Area ${widget.services.repository.areas.length + 1}",
  );
  Size _mapSize = Size.zero;
  LatLngBounds? _bounds;
  AreaDownloadEstimate? _estimate;
  AreaDownload? _download;
  Timer? _estimateDelay;
  int _estimateRequest = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _onMapSettled());
  }

  @override
  void dispose() {
    _estimateDelay?.cancel();
    _download?.removeListener(_onDownloadChanged);
    _nameController.dispose();
    super.dispose();
  }

  void _onMapSettled() {
    final MapArea? replacing = widget.replacing;
    if (replacing != null && _bounds == null) {
      _mapController.fitCamera(CameraFit.bounds(bounds: replacing.bounds, padding: _frameInsets));
    }
    _scheduleEstimate();
  }

  void _scheduleEstimate() {
    _estimateDelay?.cancel();
    _estimateDelay = Timer(const Duration(milliseconds: 500), _estimateFrame);
  }

  Future<void> _estimateFrame() async {
    if (!mounted || _mapSize.isEmpty) return;
    final MapCamera camera = _mapController.camera;
    final bounds = LatLngBounds(
      camera.screenOffsetToLatLng(_frameInsets.topLeft),
      camera.screenOffsetToLatLng(_frameInsets.deflateRect(Offset.zero & _mapSize).bottomRight),
    );
    final int request = ++_estimateRequest;
    setState(() {
      _bounds = bounds;
      _estimate = null;
    });
    final AreaDownloadEstimate estimate = await widget.services.downloader.estimate(bounds);
    if (!mounted || request != _estimateRequest) return;
    setState(() => _estimate = estimate);
  }

  void _startDownload() {
    final LatLngBounds? bounds = _bounds;
    if (bounds == null) return;
    final String name = _nameController.text.trim();
    final AreaDownload download = widget.services.downloader.start(
      name: name.isEmpty ? "Area" : name,
      bounds: bounds,
      replacing: widget.replacing,
    )..addListener(_onDownloadChanged);
    setState(() => _download = download);
  }

  void _onDownloadChanged() {
    final AreaDownload? download = _download;
    if (download == null || !mounted) return;
    if (download.status == AreaDownloadStatus.done) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("${download.name} is ready offline.")));
      Navigator.pop(context, true);
      return;
    }
    if (download.status == AreaDownloadStatus.cancelled) {
      setState(() => _download = null);
      return;
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.replacing == null ? "Download area" : "Update ${widget.replacing!.name}")),
      body: Column(
        children: [
          Expanded(child: _buildMap()),
          SafeArea(top: false, child: _buildPanel()),
        ],
      ),
    );
  }

  Widget _buildMap() {
    final isDownloading = _download != null;
    return LayoutBuilder(
      builder: (context, constraints) {
        _mapSize = constraints.biggest;
        return MediaQuery.removePadding(
          context: context,
          removeBottom: true,
          child: Stack(
            children: [
              AbsorbPointer(
                absorbing: isDownloading,
                child: BaseMap(
                  services: widget.services,
                  controller: _mapController,
                  initialCenter: widget.initialCenter,
                  initialZoom: widget.initialZoom,
                  onMapEvent: (event) {
                    if (event is MapEventMoveEnd ||
                        event is MapEventFlingAnimationEnd ||
                        event is MapEventDoubleTapZoomEnd) {
                      _scheduleEstimate();
                    }
                  },
                ),
              ),
              IgnorePointer(
                child: CustomPaint(size: constraints.biggest, painter: const _FramePainter(_frameInsets)),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildPanel() {
    final AreaDownload? download = _download;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: download == null ? _buildChooser() : _buildProgress(download),
    );
  }

  Widget _buildChooser() {
    final AreaDownloadEstimate? estimate = _estimate;
    final storageNote = widget.services.repository.storage.isPersistent
        ? ""
        : " On the web, areas stay only until you close this tab.";
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _nameController,
          decoration: const InputDecoration(labelText: "Name", border: OutlineInputBorder()),
        ),
        const SizedBox(height: 12),
        Text(_estimateText(estimate) + storageNote, style: Theme.of(context).textTheme.bodyMedium),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: estimate?.canDownload ?? false ? _startDownload : null,
          icon: const Icon(Icons.download),
          label: const Text("Download"),
        ),
      ],
    );
  }

  String _estimateText(AreaDownloadEstimate? estimate) {
    if (estimate == null) return "Measuring the area in the frame...";
    final tiles = "${formatCount(estimate.tileCount)} tiles";
    if (estimate.hasTooManyTiles) {
      return "$tiles. Zoom in: one download can hold up to ${formatCount(OpenFreeMap.maxTilesPerDownload)} tiles.";
    }
    final int? bytes = estimate.estimatedBytes;
    if (bytes == null) return "$tiles. Connect to the internet to download.";
    if (estimate.isTooLarge) return "$tiles, about ${formatBytes(bytes)}. Zoom in: one download can hold up to 50 MB.";
    return "$tiles, about ${formatBytes(bytes)}. Roads, places and the map inside the frame work offline.";
  }

  Widget _buildProgress(AreaDownload download) {
    final TextTheme textTheme = Theme.of(context).textTheme;
    final isFailed = download.status == AreaDownloadStatus.failed;
    final String status = switch (download.status) {
      AreaDownloadStatus.processing => "Preparing roads and places for offline use...",
      AreaDownloadStatus.failed => download.errorMessage ?? "Download failed.",
      _ => "Downloading ${formatBytes(download.downloadedBytes)} · ${(download.progress * 100).floor()}%",
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(download.name, style: textTheme.titleMedium),
        const SizedBox(height: 8),
        if (!isFailed)
          LinearProgressIndicator(
            value: download.status == AreaDownloadStatus.processing ? null : download.progress,
            semanticsLabel: "Download progress",
          ),
        const SizedBox(height: 8),
        Text(status, style: textTheme.bodyMedium),
        const SizedBox(height: 8),
        if (isFailed)
          OutlinedButton(onPressed: () => setState(() => _download = null), child: const Text("Choose again"))
        else
          OutlinedButton(
            onPressed: download.status == AreaDownloadStatus.downloading ? download.cancel : null,
            child: const Text("Cancel"),
          ),
      ],
    );
  }
}

class _FramePainter extends CustomPainter {
  const _FramePainter(this.insets);

  final EdgeInsets insets;

  @override
  void paint(Canvas canvas, Size size) {
    final Rect frame = insets.deflateRect(Offset.zero & size);
    final outside = Path()
      ..addRect(Offset.zero & size)
      ..addRRect(RRect.fromRectAndRadius(frame, const Radius.circular(12)))
      ..fillType = PathFillType.evenOdd;
    canvas
      ..drawPath(outside, Paint()..color = const Color(0x66000000))
      ..drawRRect(
        RRect.fromRectAndRadius(frame, const Radius.circular(12)),
        Paint()
          ..color = const Color(0xFF00897B)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3,
      );
  }

  @override
  bool shouldRepaint(_FramePainter oldDelegate) => oldDelegate.insets != insets;
}
