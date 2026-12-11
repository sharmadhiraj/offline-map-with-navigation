# Offline Map With Navigation

Flutter app: downloads an area of OpenFreeMap vector tiles (OpenMapTiles schema, zoom 0 to 14), then searches and
routes inside it offline. Android, iOS (Swift Package Manager), web (GitHub Pages, areas kept in memory).

## Commands

- `flutter analyze --fatal-infos`, `dart format -l 120 lib test`, `flutter test`
- `flutter build web --base-href "/offline-map-with-navigation/"` (Pages deploy runs on push to main)

## Layout

- `lib/data/`: OpenFreeMap client, AreaDownloader, AreaRepository and AreaStorage (files, or memory on web),
  TileFeatures (roads and places from zoom 14 tiles), RoadGraph (CSR graph, A*), RouteInstructions, RoutePlanner,
  LocationTracker, RouteFollower and PaceTracker, MapStyle and AreaTileProvider
- `lib/models/`: TileCoordinate and WorldPoint (zoom 14 x 4096 world units), MapArea, Place, RoadLine, TravelMode,
  Maneuver, RoutePlan
- `lib/features/`: map, search, route panel, navigation, download and areas screens
- `test/`: real tiles around Banepa in `test/fixtures/tiles` with a fake OpenFreeMap client; widget tests at 320 dp
  with 1.5 text scale

## Rules

- Double quotes, Semantics or tooltips on tappable widgets, `const` models.
- Lints are a copy of the flutter_essentials analysis_options.yaml (no plugin dependency in this public app).
- Keep OpenFreeMap's download terms: at most 3,000 tiles and 50 MB per area, 4 parallel requests, own User-Agent.
  Never use tile.openstreetmap.org (its policy forbids offline use).
- Keep the OpenFreeMap, OpenMapTiles and OpenStreetMap attribution visible in the app and README.
- World coordinates stay below 2^53 for the web: build keys with multiplication or records, not bit shifts.
