// The Protomaps dark map style, with more contrast for a car screen: streets lighter and wider,
// water blue, parks green, labels brighter. Protomaps styles are public domain.
//
// ignore_for_file: implementation_imports
import 'dart:convert';

import 'package:vector_tile_renderer/vector_tile_renderer.dart' show Theme;
import 'package:vector_map_tiles_pmtiles/src/themes/v4/_package.dart' as v4;
import 'package:vector_map_tiles_pmtiles/vector_map_tiles_pmtiles.dart';

const _minor = '#4c515a';
const _major = '#6d737e';
const _highway = '#8c93a0';
const _casing = '#0e0f11';
const _water = '#1b3247';
const _green = '#1a271e';

const _minorWidth = [
  'interpolate', ['exponential', 1.6], ['zoom'], //
  11, 0.5, 13, 1.2, 15, 3, 16, 5, 18, 13,
];

/// Paint changes by layer id (a key ending in '*' matches every id starting with it).
final Map<String, Map<String, Object>> _paint = {
  'background': {'background-color': _water},
  'earth': {'fill-color': '#181a1e'},
  'water': {'fill-color': _water},
  'water_stream': {'line-color': _water},
  'water_river': {'line-color': _water},
  'landuse_park': {'fill-color': _green},
  'landuse_wood': {'fill-color': _green},
  'landuse_scrub': {'fill-color': '#1b221d'},
  'landuse_urban_green': {'fill-color': _green},
  'buildings': {'fill-color': '#23262b', 'fill-opacity': 0.9},
  'roads_minor': {'line-color': _minor, 'line-width': _minorWidth},
  'roads_minor_service': {'line-color': '#41454d'},
  'roads_other': {'line-color': '#3c4047'},
  'roads_bridges_minor': {'line-color': _minor, 'line-width': _minorWidth},
  'roads_tunnels_minor': {'line-color': '#3a3e45'},
  'roads_link': {'line-color': _major},
  'roads_major': {'line-color': _major},
  'roads_bridges_link': {'line-color': _major},
  'roads_bridges_major': {'line-color': _major},
  'roads_tunnels_major': {'line-color': '#50555e'},
  'roads_highway': {'line-color': _highway},
  'roads_bridges_highway': {'line-color': _highway},
  'roads_tunnels_highway': {'line-color': '#5c626c'},
  'roads_labels_minor': {'text-color': '#9ea4ae', 'text-halo-color': _casing},
  'roads_labels_major': {'text-color': '#c3c7ce', 'text-halo-color': _casing},
  'places_locality': {'text-color': '#d5d8dd'},
  'places_subplace': {'text-color': '#9ea4ae'},
  'boundaries': {'line-color': '#59606e'},
};

/// The map style for the car.
Theme buildMapTheme() {
  final layers = (jsonDecode(jsonEncode(v4.themeDark)) as List).cast<Map<String, Object?>>();
  for (final layer in layers) {
    final id = '${layer['id']}';
    final changes = _paint[id] ?? (id.endsWith('_casing') || id.contains('_casing_') ? {'line-color': _casing} : null);
    if (changes == null) continue;
    final paint = (layer['paint'] as Map?)?.cast<String, Object?>() ?? <String, Object?>{};
    layer['paint'] = {...paint, ...changes};
  }
  return const ProtomapsThemes().build([for (final l in layers) l.cast<String, Object>()]);
}
