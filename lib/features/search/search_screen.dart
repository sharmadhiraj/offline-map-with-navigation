import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:offline_map_with_navigation/models/place.dart';
import 'package:offline_map_with_navigation/widgets/travel_text.dart';

/// Offline search over the place and street names of downloaded areas.
class SearchScreen extends StatefulWidget {
  const SearchScreen({required this.places, required this.near, super.key});

  final Future<List<Place>> places;
  final LatLng near;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  static const _maxResults = 50;
  static const _distance = Distance();

  String _query = "";

  List<Place> _matches(List<Place> places) {
    final String query = _query.trim().toLowerCase();
    if (query.isEmpty) return [];
    final seen = <String>{};
    final List<Place> matches = places.where((place) => place.name.toLowerCase().contains(query)).toList()
      ..sort((a, b) {
        final int byMatch = _matchRank(a, query) - _matchRank(b, query);
        if (byMatch != 0) return byMatch;
        return _distance(widget.near, a.point).compareTo(_distance(widget.near, b.point));
      });
    return matches.where((place) => seen.add("${place.name}|${place.category}")).take(_maxResults).toList();
  }

  static int _matchRank(Place place, String query) {
    final String name = place.name.toLowerCase();
    if (name == query) return 0;
    return name.startsWith(query) ? 1 : 2;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: _buildField()),
      body: FutureBuilder<List<Place>>(
        future: widget.places,
        builder: (context, snapshot) {
          final List<Place>? places = snapshot.data;
          if (places == null) return const Center(child: CircularProgressIndicator());
          if (places.isEmpty) {
            return _buildMessage(Icons.download_for_offline_outlined, "Download an area to search it offline.");
          }
          final List<Place> matches = _matches(places);
          if (_query.trim().isEmpty) {
            return _buildMessage(Icons.search, "Search places and streets in your downloaded areas.");
          }
          if (matches.isEmpty) return _buildMessage(Icons.search_off, "No places match \"${_query.trim()}\".");
          return _buildResults(matches);
        },
      ),
    );
  }

  Widget _buildField() {
    return TextField(
      autofocus: true,
      textInputAction: TextInputAction.search,
      decoration: const InputDecoration(hintText: "Search offline", border: InputBorder.none),
      onChanged: (value) => setState(() => _query = value),
    );
  }

  Widget _buildResults(List<Place> matches) {
    return ListView.builder(
      padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 16),
      itemCount: matches.length,
      itemBuilder: (context, index) {
        final Place place = matches[index];
        final String distance = formatDistance(_distance(widget.near, place.point));
        return ListTile(
          leading: Icon(place.category == "street" ? Icons.signpost_outlined : Icons.place_outlined),
          title: Text(place.name, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text("${place.categoryLabel} · $distance", maxLines: 1, overflow: TextOverflow.ellipsis),
          onTap: () => Navigator.pop(context, place),
        );
      },
    );
  }

  Widget _buildMessage(IconData icon, String text) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: colors.outline),
            const SizedBox(height: 12),
            Text(text, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyLarge),
          ],
        ),
      ),
    );
  }
}
