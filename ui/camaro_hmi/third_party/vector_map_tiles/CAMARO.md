# vector_map_tiles (patched copy)

Copy of [vector_map_tiles](https://pub.dev/packages/vector_map_tiles) 9.0.0-beta.9
(BSD licence, see LICENSE), used through `dependency_overrides` in `../../pubspec.yaml`.

Changes, all in `lib/src/raster/tile_loader.dart`. Upstream, a tile that never finished
left a stretched lower-zoom tile over that part of the map (grey blocks where roads seem
to stop), which showed up on the Pi:

- The raster tile queue no longer drops tiles once 100 are waiting.
- A tile that fails to render is tried up to three times, and each failure is printed
  to the log (`Map: tile ... failed`).

Drop this copy when a newer upstream release fixes it.
