# Navigation

Offline maps and turn-by-turn directions for the whole US, with no internet in the car. The
radio's **Map** page shows the map and the car, searches for addresses and places, and gives
turn-by-turn directions.

| Part | What it is | Where it runs |
|---|---|---|
| Map picture | `map.pmtiles`: vector map tiles cut from [Protomaps](https://protomaps.com)' daily OpenStreetMap build, drawn by the app (`flutter_map` + `vector_map_tiles`) | the app |
| Directions | `valhalla_tiles.tar`: road network for [Valhalla](https://github.com/valhalla/valhalla) 3.9.3 (`pip install pyvalhalla`), `camaro-valhalla` service on `127.0.0.1:8002` | the Pi |
| Search | `places.db`: towns, streets, places and house numbers from OpenStreetMap (`build_places.py`), `camaro-places` service on `127.0.0.1:8003` (`places_service.py`) | the Pi |
| GPS | a USB receiver read by gpsd on `127.0.0.1:2947`; chrony also sets the Pi's clock from it | the Pi |

Map data © OpenStreetMap contributors (ODbL).

## 1. GPS receiver

Any USB receiver with a u-blox 8 or newer chip (M8, M9 or M10), with a cable of at least 2 m.
The Camaro's steel roof blocks the signal, so put it on top of the dash under the windshield or
on the rear package tray. gpsd finds it when it's plugged in. The first fix outdoors can take a
few minutes; after that it's quick.

## 2. Build the maps (on a PC)

The whole US needs more than a Pi has to build it: about 100 GB of free disk while it works,
16 GB of memory, and several hours. Any Linux PC works, or Windows with WSL, or a Mac.

```bash
git clone https://github.com/casc-jwellis/camaro-infotainment.git
```

```bash
cd camaro-infotainment/nav
```

```bash
./build-maps.sh ~/camaro-maps
```

It downloads the US from [Geofabrik](https://download.geofabrik.de) (about 11 GB) and the map
picture from Protomaps, then builds the three files. It can be stopped and run again; finished
steps are skipped and downloads resume. To try it quickly first, build one state:

```bash
REGION=north-america/us/oklahoma ./build-maps.sh ~/test-maps
```

At the end you get about 44 GB in all (whole US, December 2026 build):

| File | Size (whole US, roughly) |
|---|---|
| `map.pmtiles` | 19 GB |
| `valhalla_tiles.tar` | 20 GB |
| `places.db` | 5 GB |

`work/` inside the folder holds the download and temporary files; delete it when done.

## 3. Install on the Pi

Copy `map.pmtiles`, `valhalla_tiles.tar` and `places.db` to `~/maps` on the Pi. A USB drive is
quickest; the NVMe has room. Then on the Pi:

```bash
cd ~/camaro-infotainment && git pull
```

```bash
nav/install-nav.sh
```

This installs gpsd, chrony (the clock from GPS) and Valhalla, adds the two services, and checks
everything. If the maps are somewhere else, give the folder: `nav/install-nav.sh /mnt/usb/maps`
(it makes `~/maps` a link to it). Then rebuild the app as usual and restart it.

Check the GPS with `cgps` (q quits). The services' logs:

```bash
journalctl --user -u camaro-valhalla -u camaro-places -n 50
```

To update the maps later, build them again on the PC, copy the new files over the old ones, and
run:

```bash
systemctl --user restart camaro-valhalla camaro-places
```

Then restart the app.

## Using it

- **Map** on the side menu. Drag to look around, + and − zoom. The target button follows the
  car again.
- **Search** (magnifier): type with the on-screen keyboard. Addresses ("410 main st", or
  "410 main st, tulsa" for another town), towns, streets, and places by name. Nearest first.
  Before typing: buttons for gas, charging, food, coffee, parking, hotels, groceries and auto
  shops near the car, and recent destinations.
- **Hold a spot on the map** to go there.
- **Go** starts directions: the next turn at the top, arrival time and distance at the bottom.
  Leave the route and a new one is found after a few seconds.
- No GPS yet? Routes start from the middle of the map, and **Settings → Demo drive** makes Go drive
  the route by itself, to try it out.

House numbers come from OpenStreetMap, which has many US addresses but not every one. If an
address isn't found, search the street and pick a point along it (hold the map).

## Testing on a computer

`nav/test/` builds a made-up map of two small towns, for trying everything without the real
data:

```bash
pip install pyvalhalla==3.9.3 osmium mapbox-vector-tile shapely pmtiles pytest
```

```bash
python -m pytest nav/test
```

`make_test_town.py` writes the towns as OpenStreetMap data, `make_test_pmtiles.py` draws them as
`map.pmtiles`, and the normal tools build the rest (`valhalla_build_tiles`, `build_places.py`).
Run the app with `CAMARO_MAPS=<folder>` to use a map folder other than `~/maps`.
