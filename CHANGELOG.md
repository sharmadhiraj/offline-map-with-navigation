# Changelog

## 2.0.0 (2026-12-11)

A rewrite. The app now downloads an area of the map and works fully offline inside it.

- Vector map from [OpenFreeMap](https://openfreemap.org) (OpenStreetMap data, no API key), drawn with the OSM Liberty
  style bundled in the app.
- Download an area: frame it on the map, see the tile count and estimated size, then download. Up to 3,000 tiles and
  50 MB per area, within OpenFreeMap's limits. Update or delete areas later.
- Offline search of places and streets inside the downloaded areas.
- Offline routing for car, bike and walking, built from the road data inside the downloaded tiles: one-way streets,
  bridges and tunnels, and road speeds per mode.
- Turn-by-turn navigation: next turn banner, distance and arrival time, rerouting when you leave the route, keeps the
  screen on. A preview mode drives the route for you.
- Android, iOS and web (on the web, downloads last until the tab closes).
- Flutter 3.47, Gradle 9.9, AGP 9.5, Kotlin DSL build files and Swift Package Manager on iOS.
- Unit, routing and small-screen widget tests on real tiles, and a CI workflow.
- Held back: geolocator stays on 14.0.x (14.2 conflicts with wakelock_plus over dbus), vector_map_tiles on
  9.0.0-beta.13 (10.x needs flutter_gpu).

### Migrating from 1.x

1.x was an early prototype that fetched routes online. Nothing carries over: install 2.0.0 fresh and download an area.

## 1.0.0 (2024-10-03)

- Prototype: OpenStreetMap raster tiles with flutter_map, zoom buttons and an online route drawn on the map.
