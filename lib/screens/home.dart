import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:offline_map_with_navigation/models/route.dart';
import 'package:offline_map_with_navigation/utils/common.dart';
import 'package:offline_map_with_navigation/utils/constants.dart';
import 'package:offline_map_with_navigation/utils/network.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  RouteData? _routeData;
  List<LatLng> _points = [];
  final MapController _mapController = MapController();
  final PageController _pageController = PageController(viewportFraction: 0.85);

  @override
  void initState() {
    super.initState();
    _fetchRouteData();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: _buildAppBar(),
      body: _buildBody(),
      bottomNavigationBar: _buildBottom(),
    );
  }

  AppBar _buildAppBar() {
    return AppBar(title: const Text(Constant.appName));
  }

  Widget _buildBody() {
    return FlutterMap(
      mapController: _mapController,
      options: MapOptions(
        initialCenter: LatLng(-16.548928, 128.859364),
        initialZoom: 10,
        onTap: (tapPosition, point) {
          setState(
              () => _points = [if (_points.isNotEmpty) _points.last, point]);
          _fetchRouteData();
        },
      ),
      children: [
        TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
        ),
        PolylineLayer(
          polylines: [
            Polyline(
              points: _routeData?.steps
                      .map((e) => e.intersections)
                      .expand((e) => e)
                      .toList() ??
                  [],
              color: Colors.blue,
              strokeWidth: 2,
            ),
          ],
        ),
        _buildZoomButton(),
      ],
    );
  }

  Widget _buildBottom() {
    return SizedBox(
      child: _routeData == null ? SizedBox.shrink() : _buildRoute(_routeData!),
    );
  }

  Widget _buildRoute(RouteData routeData) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            routeData.summary,
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          SizedBox(height: 2),
          Text(
            "${CommonUtil.formatDistance(routeData.distance)},  ${CommonUtil.formatDuration(routeData.duration)}",
          ),
          Divider(),
          _buildSteps(routeData.steps),
        ],
      ),
    );
  }

  Widget _buildSteps(List<StepData> steps) {
    return SizedBox(
      height: 72,
      child: PageView.builder(
        controller: _pageController,
        itemCount: steps.length,
        itemBuilder: (context, index) => _buildStepItem(steps[index]),
      ),
    );
  }

  Widget _buildStepItem(StepData step) {
    return Card(
      child: ListTile(
        title: Text(
          step.maneuver.getText(),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: step.getText() == null
            ? null
            : Text(
                step.getText()!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
        trailing: Text(CommonUtil.formatDistance(step.distance)),
      ),
    );
  }

  Widget _buildZoomButton() {
    return Container(
      margin: EdgeInsets.all(8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        color: Theme.of(context).colorScheme.primary,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            icon: const Icon(
              Icons.zoom_in,
              color: Colors.white,
            ),
            onPressed: () {
              _mapController.move(
                _mapController.camera.center,
                _mapController.camera.zoom + 0.5,
              );
            },
          ),
          Container(
            height: 28,
            width: 2,
            color: Colors.white,
          ),
          IconButton(
            icon: const Icon(
              Icons.zoom_out,
              color: Colors.white,
            ),
            onPressed: () {
              _mapController.move(
                _mapController.camera.center,
                _mapController.camera.zoom - 0.5,
              );
            },
          ),
        ],
      ),
    );
  }

  Future<void> _fetchRouteData() async {
    if (_points.length < 2) return;
    final RouteData routeData =
        await NetworkUtil.fetchRouteData(_points[0], _points[1]);
    setState(() => _routeData = routeData);
    if (_pageController.hasClients) {
      _pageController.jumpToPage(0);
    }
  }
}
