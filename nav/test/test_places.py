"""Builds the search database from the made-up test map and checks the answers.

    python -m pytest nav/test   (needs: pip install osmium pytest)
"""

import os
import sys

import pytest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))
sys.path.insert(0, HERE)

import build_places  # noqa: E402
import make_test_town  # noqa: E402
from places_service import Places  # noqa: E402

TESTVILLE = (35.012, -96.988)
OTHERTON = (35.012, -96.588)


@pytest.fixture(scope='module')
def places(tmp_path_factory):
    d = tmp_path_factory.mktemp('places')
    pbf, db = str(d / 'town.osm.pbf'), str(d / 'places.db')
    make_test_town.ids.update(node=0, way=0)
    make_test_town.main(pbf)
    build_places.build(pbf, db)
    return Places(db)


def names(results):
    return [r['name'] for r in results]


def test_street_key():
    assert build_places.street_key('N Oak Ave') == 'oak avenue'
    assert build_places.street_key('Main St') == 'main street'
    assert build_places.street_key('West Avenue') == 'west avenue'  # a direction that is the name stays
    assert build_places.street_key('S 1st St E') == '1st street'


def test_address_nearest_town_first(places):
    r = places.search('200 main st', *OTHERTON)
    assert r[0]['name'] == '200 Main Street' and r[0]['detail'] == 'Otherton'
    r = places.search('200 main st', *TESTVILLE)
    assert r[0]['kind'] == 'address' and r[0]['detail'] == 'Testville'


def test_address_with_town_and_abbreviations(places):
    r = places.search('200 Main Street, other', *TESTVILLE)
    assert r[0]['detail'] == 'Otherton'
    r = places.search('12 oak ave', *TESTVILLE)
    assert r[0]['name'] == '12 N Oak Ave' and r[0]['detail'] == 'Testville'


def test_names(places):
    assert names(places.search('burger', *TESTVILLE))[0] == 'Burger Barn'
    assert places.search('burger', *TESTVILLE)[0]['detail'] == '410 Main Street, Testville'
    assert names(places.search('joes', *TESTVILLE)) == ["Joe's Coffee"]
    r = places.search('main', *OTHERTON)
    mains = [x for x in r if x['name'] == 'Main Street']
    assert mains[0]['detail'] == 'Otherton'  # the nearer one first
    assert names(places.search('otherton', *TESTVILLE))[0] == 'Otherton'


def test_short_and_no_position(places):
    assert places.search('m', *TESTVILLE) == []
    assert names(places.search('testville'))[0] == 'Testville'


def test_nearby(places):
    r = places.nearby(['fuel'], *TESTVILLE)
    assert names(r) == ['QuickFuel', 'Otherton Gas']
    assert r[0]['km'] < r[1]['km']
    assert places.nearby(['cafe'], *OTHERTON)[0]['name'] == "Joe's Coffee"
    assert places.nearby(["x'; drop"], *TESTVILLE) == []
