"""Writes a small made-up map (two towns joined by a highway) as an OSM .pbf for the tests.

    python make_test_town.py out.osm.pbf

Testville sits at 35.00, -97.00 with a 6 x 6 street grid; Otherton is 0.4 degrees east and
has its own Main Street, so searches have to sort the same name by distance.
"""

import sys

import osmium

ids = {'node': 0, 'way': 0}


def next_id(kind):
    ids[kind] += 1
    return ids[kind]


def main(out):
    w = osmium.SimpleWriter(out, overwrite=True)
    grid = {}

    def node(lat, lon, tags=None):
        n = next_id('node')
        w.add_node(osmium.osm.mutable.Node(id=n, location=(lon, lat), tags=tags or {}, version=1))
        return n

    def way(nodes, tags):
        i = next_id('way')
        w.add_way(osmium.osm.mutable.Way(id=i, nodes=nodes, tags=tags, version=1))
        return i

    def town(name, lat0, lon0, avenues, streets, population):
        # Shared street corners, so the roads connect.
        pts = {}
        for r in range(6):
            for c in range(6):
                pts[r, c] = node(lat0 + r * 0.005, lon0 + c * 0.005)
        for r, name_ in enumerate(streets):  # east-west
            way([pts[r, c] for c in range(6)], {'highway': 'residential', 'name': name_})
        for c, name_ in enumerate(avenues):  # north-south
            kind = 'secondary' if name_ == 'Main Street' else 'residential'
            way([pts[r, c] for r in range(6)], {'highway': kind, 'name': name_})
        node(lat0 + 0.0125, lon0 + 0.0125, {'place': 'town', 'name': name, 'is_in:state': 'Oklahoma',
                                             'population': str(population)})
        grid[name] = pts
        return pts

    t = town('Testville', 35.0, -97.0,
             ['West Avenue', 'Oak Avenue', 'Main Street', 'Elm Avenue', 'Pine Avenue', 'East Avenue'],
             ['1st Street', '2nd Street', '3rd Street', '4th Street', '5th Street', '6th Street'], 12000)
    o = town('Otherton', 35.0, -96.6,
             ['Cedar Avenue', 'Ash Avenue', 'Main Street', 'Birch Avenue', 'Maple Avenue', 'Walnut Avenue'],
             ['A Street', 'B Street', 'C Street', 'D Street', 'E Street', 'F Street'], 900)

    # The highway between them: from Testville's east edge to Otherton's west edge, along 3rd Street.
    mid = [node(35.01, -96.97 + i * 0.05) for i in range(7)]
    way([t[2, 5], *mid, o[2, 0]], {'highway': 'primary', 'name': 'State Highway 9', 'ref': 'SH 9'})

    # Places to go.
    node(35.0105, -96.9895, {'amenity': 'fuel', 'name': 'QuickFuel', 'brand': 'QuickFuel'})
    node(35.0055, -96.6045, {'amenity': 'fuel', 'name': 'Otherton Gas'})
    b = [node(35.0152, -96.9905), node(35.0152, -96.9895), node(35.0158, -96.9895), node(35.0158, -96.9905)]
    way([*b, b[0]], {'building': 'yes', 'amenity': 'restaurant', 'name': 'Burger Barn',
                     'addr:housenumber': '410', 'addr:street': 'Main Street', 'addr:city': 'Testville'})
    node(35.0201, -96.9851, {'amenity': 'cafe', 'name': "Joe's Coffee"})

    # House numbers along Main Street in both towns (Testville's numbers run north from 100).
    for i in range(10):
        node(35.0 + i * 0.0025, -96.9898, {'addr:housenumber': str(100 + i * 50), 'addr:street': 'Main Street',
                                            'addr:city': 'Testville', 'addr:state': 'OK'})
    node(35.0050, -96.5898, {'addr:housenumber': '200', 'addr:street': 'Main Street', 'addr:city': 'Otherton'})
    node(35.0101, -96.9951, {'addr:housenumber': '12', 'addr:street': 'N Oak Ave'})
    w.close()


if __name__ == '__main__':
    main(sys.argv[1])
