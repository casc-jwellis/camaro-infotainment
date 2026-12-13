"""Offline place search for the radio: answers the app on http://127.0.0.1:8003.

    python3 places_service.py ~/maps/places.db [--port 8003]

GET /search?q=410 main st&lat=35.0&lon=-97.0   addresses, towns, streets and places by name
GET /nearby?kinds=fuel,charging_station&lat=..&lon=..   the nearest places of those kinds
GET /status                                          when the data was built

Answers are JSON: {"results": [{"name", "detail", "kind", "lat", "lon", "km"}, ...]}, nearest
and best matches first. Needs only Python's standard library.
"""

import argparse
import json
import math
import os
import re
import sqlite3
import sys
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from build_places import fold, street_key  # noqa: E402  (same folding as the database was built with)

# How much a kind of result is favoured over plain distance (smaller = sooner in the list).
CITY_WEIGHT = 0.05


def km(lat1, lon1, lat2, lon2):
    p1, p2 = math.radians(lat1), math.radians(lat2)
    a = (math.sin((p2 - p1) / 2) ** 2 +
         math.cos(p1) * math.cos(p2) * math.sin(math.radians(lon2 - lon1) / 2) ** 2)
    return 12742 * math.asin(min(1, math.sqrt(a)))


class Places:
    def __init__(self, path):
        if not os.path.exists(path):
            raise FileNotFoundError(path)
        self.path = path
        self.local = threading.local()

    @property
    def db(self):
        db = getattr(self.local, 'db', None)
        if db is None:
            db = sqlite3.connect(f'file:{self.path}?mode=ro', uri=True)
            self.local.db = db
        return db

    def status(self):
        return dict(self.db.execute('SELECT key, value FROM meta'))

    def search(self, q, lat=None, lon=None, limit=25):
        qn = ' '.join(re.findall(r'[a-z0-9]+', fold(q)))
        if len(qn.replace(' ', '')) < 2:
            return []
        here = lat is not None and lon is not None
        results = []

        # "410 main st" / "410 main st, testville": a house number on a street.
        m = re.match(r'^\s*(\d+[a-z]?)\s+([^,]+?)(?:\s*,\s*(.+))?\s*$', fold(q))
        if m and re.search(r'[a-z]', m.group(2)):
            number, street, city = m.group(1), street_key(m.group(2)), fold(m.group(3) or '').strip()
            rows = self.db.execute('SELECT number, street, city, lat, lon FROM addr '
                                   'WHERE street_key >= ? AND street_key < ? AND number = ? LIMIT 2000',
                                   (street, street + '￿', number)).fetchall()
            found = []
            for n, s, c, a, o in rows:
                if city and not fold(c or '').startswith(city):
                    continue
                d = km(lat, lon, a, o) if here else 0
                exact = street_key(s) == street
                found.append((d * (0.5 if exact else 1), {'name': f'{n} {s}', 'detail': c or '', 'kind': 'address',
                                                          'lat': a, 'lon': o, 'km': round(d, 2) if here else None}))
            found.sort(key=lambda x: x[0])
            results += [r for _, r in found[:8]]

        # Names: towns, streets and places. Every typed word must start a word of the name.
        words = re.findall(r'[a-z0-9]+', fold(q))
        match = ' '.join(f'"{w}"*' for w in words)
        rows = []
        if here:
            for box in (0.5, 2.0):  # ~50 km, then ~200 km around the car
                rows = self.db.execute(
                    'SELECT p.kind, p.name, p.detail, p.lat, p.lon, p.rank FROM place_fts f '
                    'JOIN place p ON p.id = f.rowid WHERE place_fts MATCH ? '
                    'AND p.lat BETWEEN ? AND ? AND p.lon BETWEEN ? AND ? LIMIT 3000',
                    (match, lat - box, lat + box, lon - box * 1.3, lon + box * 1.3)).fetchall()
                if len(rows) >= limit:
                    break
        # Towns anywhere, biggest first, so "dallas" finds Dallas from Oklahoma.
        rows += self.db.execute(
            "SELECT p.kind, p.name, p.detail, p.lat, p.lon, p.rank FROM place_fts f JOIN place p ON p.id = f.rowid "
            "WHERE place_fts MATCH ? AND p.kind = 'city' ORDER BY p.rank DESC LIMIT 30", (match,)).fetchall()
        if not here:
            rows += self.db.execute(
                'SELECT p.kind, p.name, p.detail, p.lat, p.lon, p.rank FROM place_fts f '
                'JOIN place p ON p.id = f.rowid WHERE place_fts MATCH ? LIMIT 200', (match,)).fetchall()

        scored, seen = [], set()
        for kind, name, detail, a, o, rank in rows:
            key = (kind, name, round(a, 3), round(o, 3))
            if key in seen:
                continue
            seen.add(key)
            d = km(lat, lon, a, o) if here else 0
            nf = ' '.join(re.findall(r'[a-z0-9]+', fold(name)))
            f = 0.25 if nf == qn else 0.5 if nf.startswith(qn) else 1.0
            if kind == 'city':
                f *= CITY_WEIGHT * (5 - min(4, rank // 10_000_000) + 1) / 2
            score = (d + 1) * f if here else -rank
            scored.append((score, {'name': name, 'detail': detail or '', 'kind': kind, 'lat': a, 'lon': o,
                                   'km': round(d, 2) if here else None}))
        scored.sort(key=lambda x: x[0])
        results += [r for _, r in scored]
        return results[:limit]

    def nearby(self, kinds, lat, lon, limit=25):
        kinds = [k for k in kinds if re.fullmatch(r'[a-z_]+', k)]
        if not kinds:
            return []
        marks = ','.join('?' * len(kinds))
        rows = []
        for box in (0.05, 0.2, 0.8, 3.0):  # ~5, 20, 80, 300 km
            rows = self.db.execute(
                f'SELECT p.kind, p.name, p.detail, p.lat, p.lon FROM poi_rtree r JOIN place p ON p.id = r.id '
                f'WHERE r.minlat >= ? AND r.maxlat <= ? AND r.minlon >= ? AND r.maxlon <= ? AND p.kind IN ({marks}) '
                f'LIMIT 5000', (lat - box, lat + box, lon - box * 1.3, lon + box * 1.3, *kinds)).fetchall()
            if len(rows) >= limit:
                break
        out = [{'name': n, 'detail': dt or '', 'kind': k, 'lat': a, 'lon': o, 'km': round(km(lat, lon, a, o), 2)}
               for k, n, dt, a, o in rows]
        out.sort(key=lambda r: r['km'])
        return out[:limit]


def make_handler(places):
    class Handler(BaseHTTPRequestHandler):
        def do_GET(self):
            url = urlparse(self.path)
            q = {k: v[0] for k, v in parse_qs(url.query).items()}

            def num(name):
                try:
                    return float(q[name])
                except (KeyError, ValueError):
                    return None

            try:
                limit = max(1, min(100, int(q.get('limit', 25))))
                if url.path == '/search':
                    body = {'results': places.search(q.get('q', ''), num('lat'), num('lon'), limit)}
                elif url.path == '/nearby':
                    if num('lat') is None or num('lon') is None:
                        return self.reply(400, {'error': 'lat and lon are needed'})
                    body = {'results': places.nearby(q.get('kinds', '').split(','), num('lat'), num('lon'), limit)}
                elif url.path == '/status':
                    body = places.status()
                else:
                    return self.reply(404, {'error': 'not found'})
            except sqlite3.Error as e:
                return self.reply(500, {'error': str(e)})
            self.reply(200, body)

        def reply(self, code, body):
            data = json.dumps(body).encode()
            self.send_response(code)
            self.send_header('Content-Type', 'application/json')
            self.send_header('Content-Length', str(len(data)))
            self.end_headers()
            self.wfile.write(data)

        def log_message(self, *args):
            pass

    return Handler


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('db')
    ap.add_argument('--port', type=int, default=8003)
    a = ap.parse_args()
    places = Places(a.db)
    print(f'Places: {a.db} {places.status()}, listening on 127.0.0.1:{a.port}', flush=True)
    ThreadingHTTPServer(('127.0.0.1', a.port), make_handler(places)).serve_forever()


if __name__ == '__main__':
    main()
