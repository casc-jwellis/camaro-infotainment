// The Protomaps dark map style, with more contrast for a car screen: streets lighter and wider,
// water blue, parks, woods and fields faintly shaded, labels brighter. Protomaps styles are public domain.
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
const _park = '#1c2720';
const _wood = '#1b241e';
const _field = '#22221b';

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
  // Parks, woods and fields as faint shading, just off the land colour.
  'landuse_park': {'fill-color': _park},
  'landuse_urban_green': {'fill-color': _park, 'fill-opacity': 1},
  'landuse_wood': {'fill-color': _wood},
  'landuse_scrub': {'fill-color': _field},
  'landuse_fields': {'fill-color': _field},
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
  'places_locality': {'text-color': '#d5d8dd', 'text-halo-color': _casing},
  'places_region': {'text-color': '#7d8491'},
  'places_country': {'text-color': '#7d8491'},
  'places_subplace': {'text-color': '#9ea4ae'},
  'boundaries': {'line-color': '#59606e'},
};

/// Bigger labels for reading at a glance (sizes by zoom).
const Map<String, Object> _labelSize = {
  'roads_labels_minor': ['interpolate', ['linear'], ['zoom'], 14, 13, 17, 16],
  'roads_labels_major': ['interpolate', ['linear'], ['zoom'], 11, 13, 17, 17],
  'places_locality': ['interpolate', ['linear'], ['zoom'], 6, 13, 14, 20],
};

/// Street names from a little further out than Protomaps shows them.
const Map<String, int> _labelMinZoom = {'roads_labels_minor': 14};

/// The map style for the car.
Theme buildMapTheme() {
  final layers = (jsonDecode(jsonEncode(v4.themeDark)) as List).cast<Map<String, Object?>>();
  // Of the coloured areas, only parks, woods and fields (faintly): schools, hospitals, industry,
  // buildings and the rest just add clutter at a glance.
  const shaded = {'landuse_park', 'landuse_urban_green', 'landuse_wood', 'landuse_scrub'};
  layers.removeWhere((l) =>
      ('${l['id']}'.startsWith('landuse_') && !shaded.contains(l['id'])) || l['id'] == 'buildings');
  // Protomaps' style doesn't shade farmland or meadows, which is most of the countryside.
  layers.insert(layers.indexWhere((l) => l['id'] == 'earth') + 1, {
    'id': 'landuse_fields',
    'type': 'fill',
    'source': 'protomaps',
    'source-layer': 'landuse',
    'filter': ['in', 'kind', 'farmland', 'meadow', 'orchard', 'vineyard'],
    'paint': <String, Object?>{},
  });
  for (final layer in layers) {
    final id = '${layer['id']}';
    if (layer['type'] == 'symbol') {
      // Protomaps picks the label by language and script with expressions the renderer doesn't
      // understand (so nothing showed): use the plain name. No icons (no sprite sheet offline).
      final layout = (layer['layout'] as Map).cast<String, Object?>();
      layout['text-field'] = ['get', 'name'];
      layout.removeWhere((k, _) => k.startsWith('icon-'));
      // Plain values where Protomaps uses expressions the renderer drops the layer for.
      if (layout['text-font'] is List && (layout['text-font'] as List).first is! String) {
        layout['text-font'] = ['Noto Sans Medium'];
      }
      if (layout['text-anchor'] is List) layout['text-anchor'] = 'center';
      if (_labelSize[id] case final size?) layout['text-size'] = size;
      layer['layout'] = layout;
      if (_labelMinZoom[id] case final z?) layer['minzoom'] = z;
    }
    final changes = _paint[id] ?? (id.endsWith('_casing') || id.contains('_casing_') ? {'line-color': _casing} : null);
    if (changes == null) continue;
    final paint = (layer['paint'] as Map?)?.cast<String, Object?>() ?? <String, Object?>{};
    layer['paint'] = {...paint, ...changes};
  }
  // Town names win over street names where they overlap (the first label placed keeps its
  // space): move the place labels ahead of the other labels.
  final firstLabel = layers.indexWhere((l) => l['type'] == 'symbol');
  final places = [for (final l in layers) if ('${l['id']}'.startsWith('places_')) l];
  layers
    ..removeWhere(places.contains)
    ..insertAll(firstLabel, places.reversed); // countries, states, towns, then neighbourhoods
  return const ProtomapsThemes().build([for (final l in layers) l.cast<String, Object>()]);
}
