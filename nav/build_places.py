"""Builds the offline search database (towns, streets, places like gas stations, and house
addresses) from an OpenStreetMap extract.

    python build_places.py us-latest.osm.pbf places.db [--cache DIR]

Runs on a PC (an hour or two for the whole US). The Raspberry Pi only reads the result with
places_service.py.
"""

import argparse
import math
import os
import re
import sqlite3
import sys
import time


# Towns and neighbourhoods people search for, with how much each counts when names tie.
PLACE_RANK = {'city': 5, 'town': 4, 'village': 3, 'suburb': 2, 'hamlet': 2, 'neighbourhood': 1, 'quarter': 1}

# Places to go: (tag key, values or None for any value). The value becomes the kind.
POI_TAGS = {
    'amenity': {
        'fuel', 'charging_station', 'restaurant', 'fast_food', 'cafe', 'bar', 'pub', 'parking', 'hospital',
        'clinic', 'pharmacy', 'bank', 'atm', 'police', 'fire_station', 'post_office', 'library', 'school',
        'college', 'university', 'place_of_worship', 'cinema', 'theatre', 'townhall', 'courthouse', 'car_wash',
        'car_rental', 'veterinary', 'dentist', 'doctors', 'ice_cream', 'marketplace', 'community_centre',
        'arts_centre', 'events_venue', 'toilets', 'bus_station', 'ferry_terminal', 'nightclub',
    },
    'shop': None,
    'tourism': {'hotel', 'motel', 'guest_house', 'hostel', 'camp_site', 'caravan_site', 'museum', 'attraction',
                'viewpoint', 'zoo', 'theme_park', 'information', 'gallery', 'aquarium', 'picnic_site'},
    'leisure': {'park', 'stadium', 'golf_course', 'sports_centre', 'marina', 'nature_reserve', 'fitness_centre',
                'water_park', 'track', 'swimming_pool'},
    'aeroway': {'aerodrome'},
    'highway': {'rest_area', 'services'},
    'office': None,
    'craft': None,
    'historic': {'monument', 'memorial', 'castle', 'fort', 'ruins', 'building', 'battlefield'},
}

# Kept even without a name (shown by their brand, or a plain label).
UNNAMED_OK = {'fuel': 'Gas station', 'charging_station': 'Charging station', 'parking': 'Parking',
              'rest_area': 'Rest area', 'toilets': 'Restrooms'}

ROADS = {'motorway', 'trunk', 'primary', 'secondary', 'tertiary', 'unclassified', 'residential', 'living_street',
         'motorway_link', 'trunk_link', 'primary_link', 'secondary_link', 'tertiary_link', 'service', 'road'}

# Street words, written out the long way so "Main St" and "main street" match.
ABBREV = {
    'st': 'street', 'str': 'street', 'ave': 'avenue', 'av': 'avenue', 'rd': 'road', 'dr': 'drive', 'blvd': 'boulevard',
    'ln': 'lane', 'ct': 'court', 'pl': 'place', 'hwy': 'highway', 'pkwy': 'parkway', 'cir': 'circle', 'ter': 'terrace',
    'trl': 'trail', 'sq': 'square', 'fwy': 'freeway', 'expy': 'expressway', 'tpke': 'turnpike', 'mt': 'mount',
    'ft': 'fort', 'hts': 'heights', 'xing': 'crossing', 'aly': 'alley', 'cv': 'cove', 'pt': 'point',
    'n': 'north', 's': 'south', 'e': 'east', 'w': 'west', 'ne': 'northeast', 'nw': 'northwest', 'se': 'southeast',
    'sw': 'southwest',
}
DIRECTIONS = {'north', 'south', 'east', 'west', 'northeast', 'northwest', 'southeast', 'southwest'}
STREET_TYPES = set(ABBREV.values()) - DIRECTIONS - {'mount', 'fort'}


def street_key(name):
    """'N Oak Ave' -> 'oak avenue': lower case, words written out, leading/trailing direction dropped."""
    words = [ABBREV.get(w, w) for w in re.findall(r'[a-z0-9]+', fold(name))]
    # Only when a real name is left: "West Avenue" keeps its "west".
    if len(words) > 1 and words[0] in DIRECTIONS and any(w not in STREET_TYPES for w in words[1:]):
        words = words[1:]
    if len(words) > 1 and words[-1] in DIRECTIONS and any(w not in STREET_TYPES for w in words[:-1]):
        words = words[:-1]
    return ' '.join(words)


_ACCENTS = str.maketrans('àáâãäåçèéêëìíîïñòóôõöøùúûüýÿ', 'aaaaaaceeeeiiiinoooooouuuuyy')


def fold(s):
    return s.lower().translate(_ACCENTS).replace("'", '').replace('’', '')


SCHEMA = """
CREATE TABLE place(id INTEGER PRIMARY KEY, kind TEXT, name TEXT, detail TEXT, lat REAL, lon REAL, rank INTEGER);
CREATE TABLE addr(id INTEGER PRIMARY KEY, street_key TEXT, number TEXT, street TEXT, city TEXT, lat REAL, lon REAL);
CREATE TABLE meta(key TEXT PRIMARY KEY, value TEXT);
"""

INDEXES = """
CREATE VIRTUAL TABLE place_fts USING fts5(name, content='', tokenize='unicode61 remove_diacritics 2',
    prefix='2 3 4');
INSERT INTO place_fts(rowid, name) SELECT id, replace(replace(name, '''', ''), '’', '') FROM place;
CREATE VIRTUAL TABLE poi_rtree USING rtree(id, minlat, maxlat, minlon, maxlon);
INSERT INTO poi_rtree SELECT id, lat, lat, lon, lon FROM place WHERE kind NOT IN ('city', 'street');
CREATE INDEX addr_key ON addr(street_key, number);
"""


class Collector:
    def __init__(self, db):
        self.db = db
        self.places, self.streets, self.addrs = [], [], []
        self.counts = {'place': 0, 'poi': 0, 'street': 0, 'addr': 0}

    def flush(self, force=False):
        if force or len(self.places) > 50000:
            self.db.executemany('INSERT INTO place(kind,name,detail,lat,lon,rank) VALUES (?,?,?,?,?,?)', self.places)
            self.places = []
        if force or len(self.streets) > 50000:
            self.db.executemany('INSERT INTO street_raw VALUES (?,?,?)', self.streets)
            self.streets = []
        if force or len(self.addrs) > 50000:
            self.db.executemany('INSERT INTO addr(street_key,number,street,city,lat,lon) VALUES (?,?,?,?,?,?)',
                                self.addrs)
            self.addrs = []

    def add(self, obj, lat, lon):
        tags = obj.tags
        name = tags.get('name')
        place = tags.get('place')
        if place in PLACE_RANK and name:
            state = tags.get('is_in:state') or tags.get('addr:state') or tags.get('is_in:state_code') or ''
            try:
                pop = int(re.sub(r'\D', '', tags.get('population', '0')) or 0)
            except ValueError:
                pop = 0
            # Rank: the kind of place first, then population.
            rank = PLACE_RANK[place] * 10_000_000 + min(pop, 9_999_999)
            self.places.append(('city', name, state, lat, lon, rank))
            self.counts['place'] += 1
        else:
            kind = None
            for key, values in POI_TAGS.items():
                v = tags.get(key)
                if v and (values is None or v in values):
                    kind = v if key != 'office' else 'office'
                    break
            label = name or (tags.get('brand') or tags.get('operator') or UNNAMED_OK.get(kind) if kind in UNNAMED_OK
                             else None)
            if kind and label:
                where = ' '.join(x for x in (tags.get('addr:housenumber'), tags.get('addr:street')) if x)
                city = tags.get('addr:city', '')
                self.places.append((kind, label, ', '.join(x for x in (where, city) if x), lat, lon, 0))
                self.counts['poi'] += 1
            elif obj.is_way() and name and tags.get('highway') in ROADS:
                self.streets.append((name, lat, lon))
                self.counts['street'] += 1
        number, street = tags.get('addr:housenumber'), tags.get('addr:street')
        if number and street:
            for n in re.split(r'\s*[;,]\s*', number)[:4]:
                self.addrs.append((street_key(street), n.strip().lower(), street, tags.get('addr:city', ''), lat, lon))
                self.counts['addr'] += 1
        self.flush()


def where(obj, osmium):
    """A point for the object: the node itself, or the middle of a way."""
    if obj.is_node():
        return (obj.location.lat, obj.location.lon) if obj.location.valid() else None
    nodes = obj.nodes
    if len(nodes) == 0:
        return None
    if obj.is_closed() and len(nodes) > 2:
        # A building or area: the average of its corners.
        pts = [n.location for n in nodes if n.location.valid()]
        if not pts:
            return None
        return sum(p.lat for p in pts) / len(pts), sum(p.lon for p in pts) / len(pts)
    loc = nodes[len(nodes) // 2].location
    return (loc.lat, loc.lon) if loc.valid() else None


def kind_has_street(detail):
    """True for '410 Main Street' (a street address), false for 'Tulsa' (already a town)."""
    return bool(re.match(r'\d', detail))


class TownGrid:
    """Finds the nearest town for a point (streets and places that don't say which town they're in)."""

    def __init__(self, rows):
        self.cells = {}
        for name, lat, lon, rank in list(rows):
            # Decide town-or-village now and keep only that, not the rank number itself. (On the
            # whole-US build under Python 3.14, a stored rank once came back as a different object
            # later; keeping a plain True/False sidesteps that.)
            town = isinstance(rank, int) and rank >= 40_000_000
            self.cells.setdefault((int(lat * 5), int(lon * 5)), []).append((str(name), float(lat), float(lon), town))

    def nearest(self, lat, lon):
        cy, cx = int(lat * 5), int(lon * 5)
        best, best_d = '', 1e9
        for ring in range(3):  # up to ~60 km away
            for dy in range(-ring, ring + 1):
                for dx in range(-ring, ring + 1):
                    if max(abs(dy), abs(dx)) != ring:
                        continue
                    for name, plat, plon, town in self.cells.get((cy + dy, cx + dx), ()):
                        d = (plat - lat) ** 2 + ((plon - lon) * math.cos(math.radians(lat))) ** 2
                        # A village counts only when it's much closer than the nearest town.
                        d *= 1.0 if town is True else 4.0
                        if d < best_d:
                            best, best_d = name, d
            if best and ring >= 1:
                break
        return best


def build(pbf, out, cache=None):
    # Only building needs osmium; the Pi's search service imports this file without it.
    import osmium

    started = time.time()
    tmp = out + '.tmp'
    if os.path.exists(tmp):
        os.remove(tmp)
    db = sqlite3.connect(tmp)
    db.executescript('PRAGMA journal_mode=OFF; PRAGMA synchronous=OFF;' + SCHEMA +
                     'CREATE TABLE street_raw(name TEXT, lat REAL, lon REAL);')
    c = Collector(db)

    # Large files keep the node locations in a file on disk instead of memory.
    big = os.path.getsize(pbf) > 500_000_000
    storage = 'flex_mem'
    if big:
        cache = cache or os.path.dirname(os.path.abspath(out))
        storage = 'sparse_file_array,' + os.path.join(cache, 'node-locations.cache')
    fp = (osmium.FileProcessor(pbf, osmium.osm.NODE | osmium.osm.WAY)
          .with_locations(storage)
          .with_filter(osmium.filter.KeyFilter('name', 'addr:housenumber', 'place', 'amenity', 'brand')))
    n = 0
    for obj in fp:
        n += 1
        if n % 1_000_000 == 0:
            print(f'  {n // 1_000_000}M objects, {c.counts} ({time.time() - started:.0f}s)', flush=True)
        try:
            pt = where(obj, osmium)
        except osmium.InvalidLocationError:
            pt = None
        if pt:
            c.add(obj, *pt)
    c.flush(force=True)
    if big:
        try:
            os.remove(storage.split(',', 1)[1])
        except OSError:
            pass
    print(f'Read {n} objects: {c.counts}', flush=True)

    # One entry per street name per ~5 km, then fill in the nearest town where nothing says.
    towns = TownGrid(db.execute("SELECT name, lat, lon, rank FROM place WHERE kind = 'city'"))
    rows = db.execute('SELECT name, AVG(lat), AVG(lon) FROM street_raw '
                      'GROUP BY name, CAST(lat * 20 AS INT), CAST(lon * 20 AS INT)').fetchall()
    db.executemany('INSERT INTO place(kind,name,detail,lat,lon,rank) VALUES (?,?,?,?,?,0)',
                   (('street', name, towns.nearest(lat, lon), lat, lon) for name, lat, lon in rows))
    db.execute('DROP TABLE street_raw')
    print(f'{len(rows)} streets', flush=True)
    # Places without a town in their address, and addresses without a city: the nearest town.
    fix = []
    for rowid, lat, lon, detail in db.execute("SELECT id, lat, lon, detail FROM place "
                                              "WHERE kind != 'city' AND instr(detail, ',') = 0").fetchall():
        town = towns.nearest(lat, lon)
        if town and detail.lower() != town.lower():
            fix.append((f'{detail}, {town}' if detail and kind_has_street(detail) else town if not detail else detail,
                        rowid))
    db.executemany('UPDATE place SET detail = ? WHERE id = ?', fix)
    fix = [(towns.nearest(lat, lon), rowid)
           for rowid, lat, lon in db.execute("SELECT id, lat, lon FROM addr WHERE city = ''").fetchall()]
    db.executemany('UPDATE addr SET city = ? WHERE id = ?', fix)
    del fix

    print('Indexing...', flush=True)
    db.executescript(INDEXES)
    db.execute("INSERT INTO meta VALUES ('built', ?)", (time.strftime('%Y-%m-%d'),))
    db.execute("INSERT INTO meta VALUES ('source', ?)", (os.path.basename(pbf),))
    db.commit()
    db.execute('VACUUM')
    db.close()
    os.replace(tmp, out)
    print(f'Wrote {out} ({os.path.getsize(out) / 1e6:.0f} MB) in {time.time() - started:.0f}s')


if __name__ == '__main__':
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('pbf')
    ap.add_argument('out')
    ap.add_argument('--cache', help='directory for the temporary node-location file (large extracts)')
    a = ap.parse_args()
    if not os.path.exists(a.pbf):
        sys.exit(f'{a.pbf} not found')
    build(a.pbf, a.out, a.cache)
