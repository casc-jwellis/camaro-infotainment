"""Draws the made-up test towns (make_test_town.py) as a small Protomaps-style map file, for
trying the radio's map page on a computer without the real US map.

    pip install osmium mapbox-vector-tile shapely pmtiles
    python make_test_pmtiles.py town.osm.pbf test.pmtiles

Then run the app with CAMARO_MAPS pointing at the folder holding test.pmtiles renamed to
map.pmtiles.
"""

import gzip
import math
import sys

import mapbox_vector_tile
import osmium
from pmtiles.tile import Compression, TileType, zxy_to_tileid
from pmtiles.writer import Writer

ROAD_KIND = {'motorway': 'highway', 'trunk': 'major_road', 'primary': 'major_road', 'secondary': 'major_road',
             'tertiary': 'major_road', 'residential': 'minor_road', 'unclassified': 'minor_road'}


def merc(lon, lat):
    x = math.radians(lon) * 6378137
    y = math.log(math.tan(math.pi / 4 + math.radians(lat) / 2)) * 6378137
    return x, y


def tile_bounds(z, x, y):
    n = 2 ** z
    size = 2 * math.pi * 6378137 / n
    minx = -math.pi * 6378137 + x * size
    maxy = math.pi * 6378137 - y * size
    return minx, maxy - size, minx + size, maxy


def tiles_for(lon0, lat0, lon1, lat1, z):
    n = 2 ** z

    def tx(lon):
        return int((lon + 180) / 360 * n)

    def ty(lat):
        r = math.radians(lat)
        return int((1 - math.log(math.tan(r) + 1 / math.cos(r)) / math.pi) / 2 * n)

    for x in range(tx(lon0), tx(lon1) + 1):
        for y in range(ty(lat1), ty(lat0) + 1):
            yield x, y


def main(pbf, out):
    roads, places = [], []
    for o in osmium.FileProcessor(pbf).with_locations():
        if o.is_way() and o.tags.get('highway') in ROAD_KIND:
            pts = [merc(n.lon, n.lat) for n in o.nodes]
            roads.append((pts, {'kind': ROAD_KIND[o.tags['highway']], 'name': o.tags.get('name', ''),
                                'kind_detail': o.tags['highway'], 'min_zoom': 6}))
        elif o.is_node() and o.tags.get('place'):
            places.append((merc(o.location.lon, o.location.lat),
                           {'kind': 'locality', 'name': o.tags['name'], 'min_zoom': 6, 'population_rank': 8}))

    lon0, lat0, lon1, lat1 = -97.1, 34.9, -96.5, 35.1
    lake = [merc(-96.80, 35.03), merc(-96.74, 35.03), merc(-96.74, 35.06), merc(-96.80, 35.06)]
    tiles = []
    for z in range(6, 16):
        for x, y in tiles_for(lon0, lat0, lon1, lat1, z):
            b = tile_bounds(z, x, y)
            land = [(b[0], b[1]), (b[2], b[1]), (b[2], b[3]), (b[0], b[3])]
            layers = [
                {'name': 'earth', 'features': [{'geometry': poly(land), 'properties': {'kind': 'earth'}}]},
                {'name': 'water', 'features': [{'geometry': poly(lake), 'properties': {'kind': 'water', 'name': 'Test Lake'}}]},
                {'name': 'roads', 'features': [{'geometry': line(p), 'properties': props} for p, props in roads]},
                {'name': 'places', 'features': [{'geometry': f'POINT({p[0]} {p[1]})', 'properties': props} for p, props in places]},
            ]
            data = mapbox_vector_tile.encode(layers, default_options={'quantize_bounds': b, 'extents': 4096})
            tiles.append((zxy_to_tileid(z, x, y), gzip.compress(data)))
    tiles.sort()
    with open(out, 'wb') as f:
        w = Writer(f)
        for tid, data in tiles:
            w.write_tile(tid, data)
        e0, n0 = int(lon0 * 1e7), int(lat0 * 1e7)
        w.finalize(
            {
                'tile_type': TileType.MVT,
                'tile_compression': Compression.GZIP,
                'min_zoom': 6, 'max_zoom': 15,
                'min_lon_e7': e0, 'min_lat_e7': n0, 'max_lon_e7': int(lon1 * 1e7), 'max_lat_e7': int(lat1 * 1e7),
                'center_zoom': 13, 'center_lon_e7': int(-96.99 * 1e7), 'center_lat_e7': int(35.01 * 1e7),
            },
            {'name': 'Camaro test towns', 'vector_layers': [{'id': n} for n in ('earth', 'water', 'roads', 'places')]},
        )
    print(f'{out}: {len(tiles)} tiles')


def poly(pts):
    return 'POLYGON((' + ', '.join(f'{x} {y}' for x, y in pts + pts[:1]) + '))'


def line(pts):
    return 'LINESTRING(' + ', '.join(f'{x} {y}' for x, y in pts) + ')'


if __name__ == '__main__':
    main(sys.argv[1], sys.argv[2])
