# Offline Map With Navigation

A Flutter app that downloads an area of the OpenStreetMap map, then searches it and gives
turn-by-turn directions
with no connection. Free, open data and no API key.

**Live demo (web):** https://sharmadhiraj.github.io/offline-map-with-navigation/

<img src="screenshots/demo.gif" width="260" alt="Searching Thamel offline, planning a route and previewing the turn-by-turn navigation">

## Features

- **Vector map** of the whole world from [OpenFreeMap](https://openfreemap.org), drawn on the device
  with a bundled
  OSM Liberty style.
- **Download an area:** move the frame over the place you need, see the tile count and estimated
  size, then
  download. Areas can be updated or deleted later.
- **Offline search** of places, shops and streets inside your downloaded areas.
- **Offline routing** for car, bike and walking: one-way streets, bridges and tunnels, footways and
  road speeds per
  mode.
- **Turn-by-turn navigation:** next turn banner, distance and arrival time, rerouting when you leave
  the route, and
  the screen stays on. **Preview** drives the route for you.
- Long-press the map to route to or from any point.
- Android, iOS and the web. On the web, downloaded areas last until the tab closes.

<table>
  <tr>
    <th>Offline area</th>
    <th>Download</th>
    <th>Route</th>
    <th>Navigation</th>
    <th>Search</th>
  </tr>
  <tr>
    <td><img src="screenshots/map.png" width="135" alt="Offline area screen"></td>
    <td><img src="screenshots/download.png" width="135" alt="Download screen"></td>
    <td><img src="screenshots/route.png" width="135" alt="Route screen"></td>
    <td><img src="screenshots/navigation.png" width="135" alt="Navigation screen"></td>
    <td><img src="screenshots/search.png" width="135" alt="Search screen"></td>
  </tr>
</table>

## Run it

```sh
git clone https://github.com/sharmadhiraj/offline-map-with-navigation.git
cd offline-map-with-navigation
flutter pub get
flutter run
```

Requires Flutter 3.47 or newer (Dart 3.13).

## How it works

1. **Map.** OpenFreeMap serves [OpenMapTiles](https://openmaptiles.org) vector tiles (zoom 0 to 14).
   [vector_map_tiles](https://pub.dev/packages/vector_map_tiles) draws them in a
   [flutter_map](https://pub.dev/packages/flutter_map) layer. `AreaTileProvider` serves a tile from
   a downloaded
   area first and falls back to the network.
2. **Download.** `AreaDownloader` lists every tile from zoom 0 to 14 that covers the frame and
   fetches them four at a
   time with retries. Tiles are saved as files under `areas/<id>/tiles/z/x/y.pbf`.
3. **Roads and places.** In a background isolate, `TileFeatures` reads the zoom 14 tiles once: the
   `transportation`
   layer becomes road lines (class, one-way, bridge, access), and named places, POIs and streets
   become a search
   list. Both are saved with the area.
4. **Routing graph.** `RoadGraph` joins the road lines of all areas into one graph. Lines that cross
   a tile edge are
   stitched, crossings become junctions (except bridges and tunnels), and duplicates from
   overlapping areas are
   dropped.
5. **Routes.** A* by travel time, per mode, in a background isolate. `RouteInstructions` turns the
   path into steps ("Turn left onto Kanti Path") from the turn angle at each junction.
6. **Navigation.** `RouteFollower` snaps each GPS fix to the route. After three fixes more than 40 m
   away it reroutes
   offline. A pace tracker blends your recent speed into the arrival time.

```
lib/
  main.dart                  app and theme
  data/                      OpenFreeMap client, downloader, storage, tile parsing, road graph, planner, location
  models/                    tile coordinates, areas, places, road lines, travel modes, maneuvers, route plans
  features/                  map, search, route panel, navigation, download and areas screens
  widgets/                   base map and formatting helpers
test/                        models, routing and downloads on real tiles, small-screen widget tests
```

## Limits

- An area is at most 3,000 tiles and 50 MB, which is OpenFreeMap's limit for one download (about a
  city).
  Download more areas to cover more.
- Routing knows one-way streets and access rules, but not turn restrictions, traffic or live
  closures.
- The road data comes from zoom 14 tiles, which simplify some geometry, so small lanes may be
  missing.
- No address or house number search, and no voice guidance.

## Data and credits

- Map data © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright), under the
  [ODbL](https://opendatacommons.org/licenses/odbl/).
- Tiles: [OpenFreeMap](https://openfreemap.org) using the [OpenMapTiles](https://openmaptiles.org)
  schema. The app
  follows OpenFreeMap's terms for downloads: at most 3,000 tiles and 50 MB per area, four requests
  at a time and its
  own User-Agent.
- Style: [OSM Liberty](https://github.com/maputnik/osm-liberty) (BSD-3-Clause code, CC BY 4.0
  design) with
  [Maki](https://github.com/mapbox/maki) icons (CC0), as published by OpenFreeMap.
- The public OpenStreetMap tile server is not used: its
  [tile usage policy](https://operations.osmfoundation.org/policies/tiles/) does not allow offline
  downloads.

## Migrating from 1.x

1.x was an early prototype that drew raster tiles and fetched routes from an online server. 2.0.0 is
a rewrite with
nothing to migrate: install it and download an area. See [CHANGELOG.md](CHANGELOG.md).

## License

[MIT](LICENSE)
