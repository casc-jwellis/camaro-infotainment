#!/usr/bin/env bash
# Builds the offline maps for the radio: the map picture, the road network for directions, and
# the search database. Run it on a PC (Linux, Windows with WSL, or a Mac), then copy the folder
# it makes onto the Pi.
#
#   ./build-maps.sh [OUT_DIR]          whole US (default folder: ./camaro-maps)
#   REGION=north-america/us/oklahoma ./build-maps.sh test-maps     one state, for a quick try
#
# Needs: python3 with venv, curl, about 100 GB free disk while it works (about 44 GB at the
# end for the whole US), 16 GB of memory for the whole US, and an internet connection. Takes several hours.
# Safe to stop and run again: finished steps are skipped and downloads resume.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OUT="$(mkdir -p "${1:-camaro-maps}" && cd "${1:-camaro-maps}" && pwd)"
WORK="${WORK:-$OUT/work}"
REGION="${REGION:-north-america/us}"
VALHALLA_VERSION=3.9.3 # the Pi runs the same version (install-nav.sh)
THREADS="${THREADS:-$(nproc 2>/dev/null || sysctl -n hw.ncpu)}"
mkdir -p "$WORK"
PBF="$WORK/$(basename "$REGION")-latest.osm.pbf"

step() { printf '\n== %s\n' "$*"; }

step "Tools (Python packages in $WORK/venv)"
if [ ! -x "$WORK/venv/bin/valhalla_build_tiles" ]; then
  python3 -m venv "$WORK/venv"
  "$WORK/venv/bin/pip" install --quiet --upgrade pip
  "$WORK/venv/bin/pip" install --quiet "pyvalhalla==$VALHALLA_VERSION" osmium
fi
export PATH="$WORK/venv/bin:$PATH"
PY="$WORK/venv/bin/python"

PMTILES="$(command -v pmtiles || true)"
if [ -z "$PMTILES" ]; then
  PMTILES="$WORK/pmtiles"
  if [ ! -x "$PMTILES" ]; then
    # The pmtiles tool from its latest GitHub release, for this computer.
    url="$(curl -fsSL https://api.github.com/repos/protomaps/go-pmtiles/releases/latest | "$PY" -c '
import json, platform, sys
osname = {"Linux": "linux", "Darwin": "darwin"}[platform.system()]
arch = {"x86_64": "x86_64", "amd64": "x86_64", "aarch64": "arm64", "arm64": "arm64"}[platform.machine().lower()]
for a in json.load(sys.stdin)["assets"]:
    n = a["name"].lower()
    if osname in n and arch in n and (n.endswith(".tar.gz") or n.endswith(".zip")):
        print(a["browser_download_url"]); break
')"
    [ -n "$url" ] || { echo "No pmtiles download for this computer; install it from github.com/protomaps/go-pmtiles"; exit 1; }
    curl -fL -o "$WORK/pmtiles-download" "$url"
    case "$url" in
      *.zip) (cd "$WORK" && unzip -o -q pmtiles-download pmtiles) ;;
      *) tar -xzf "$WORK/pmtiles-download" -C "$WORK" pmtiles ;;
    esac
    rm -f "$WORK/pmtiles-download"
    chmod +x "$PMTILES"
  fi
fi

step "OpenStreetMap data: $REGION (Geofabrik)"
base="https://download.geofabrik.de/$REGION-latest.osm.pbf"
if [ ! -f "$PBF.ok" ]; then
  curl -fL -C - --retry 5 -o "$PBF" "$base"
  curl -fsSL -o "$PBF.md5" "$base.md5"
  "$PY" - "$PBF" <<'PYEOF' || { echo "Download is damaged; delete $PBF and run again"; exit 1; }
import hashlib, sys
pbf = sys.argv[1]
h = hashlib.md5()
with open(pbf, 'rb') as f:
    for chunk in iter(lambda: f.read(1 << 24), b''):
        h.update(chunk)
sys.exit(0 if h.hexdigest() == open(pbf + '.md5').read().split()[0] else 1)
PYEOF
  touch "$PBF.ok"
fi

step "Map picture (Protomaps)"
if [ ! -f "$OUT/map.pmtiles" ]; then
  # The area to cut out: the whole US is three boxes (lower 48, Alaska, Hawaii); anything else
  # uses the box that comes with the OpenStreetMap download.
  "$PY" - "$PBF" "$REGION" >"$WORK/region.geojson" <<'EOF'
import json, sys
import osmium
pbf, region = sys.argv[1], sys.argv[2]
if region.rstrip('/').endswith('north-america/us'):
    boxes = [(-125.0, 24.3, -66.8, 49.5), (-170.0, 51.0, -129.9, 71.5), (-160.6, 18.8, -154.6, 22.4)]
else:
    b = osmium.io.Reader(pbf, osmium.osm.osm_entity_bits.NOTHING).header().box()
    boxes = [(b.bottom_left.lon, b.bottom_left.lat, b.top_right.lon, b.top_right.lat)]
poly = [[[[w, s], [e, s], [e, n], [w, n], [w, s]]] for w, s, e, n in boxes]
print(json.dumps({'type': 'MultiPolygon', 'coordinates': poly}))
EOF
  # The newest daily world map from build.protomaps.com (only a few recent days are kept).
  src=""
  for i in $(seq 0 10); do
    d="$(date -u -d "-$i day" +%Y%m%d 2>/dev/null || date -u -v-"$i"d +%Y%m%d)"
    if curl -fsI "https://build.protomaps.com/$d.pmtiles" >/dev/null; then src="https://build.protomaps.com/$d.pmtiles"; break; fi
  done
  [ -n "$src" ] || { echo "Couldn't find a recent map at build.protomaps.com"; exit 1; }
  echo "From $src"
  "$PMTILES" extract "$src" "$WORK/map.pmtiles" --region="$WORK/region.geojson" --download-threads=8
  mv "$WORK/map.pmtiles" "$OUT/map.pmtiles"
fi

step "Road network for directions (Valhalla $VALHALLA_VERSION)"
if [ ! -f "$OUT/valhalla_tiles.tar" ]; then
  valhalla_build_config \
    --mjolnir-tile-dir "$WORK/valhalla_tiles" \
    --mjolnir-tile-extract "$WORK/valhalla_tiles.tar" \
    --mjolnir-admin "$WORK/admins.sqlite" \
    --mjolnir-timezone "" \
    --mjolnir-concurrency "$THREADS" >"$WORK/valhalla.json"
  [ -f "$WORK/admins.sqlite" ] || valhalla_build_admins -c "$WORK/valhalla.json" "$PBF"
  rm -rf "$WORK/valhalla_tiles"
  valhalla_build_tiles -c "$WORK/valhalla.json" "$PBF"
  valhalla_build_extract -c "$WORK/valhalla.json" -v
  mv "$WORK/valhalla_tiles.tar" "$OUT/valhalla_tiles.tar"
  rm -rf "$WORK/valhalla_tiles"
fi

step "Search (addresses, towns, streets, places)"
if [ ! -f "$OUT/places.db" ]; then
  "$PY" "$HERE/build_places.py" "$PBF" "$OUT/places.db" --cache "$WORK"
fi

cat >"$OUT/README.txt" <<EOF
Offline maps for the Camaro radio, built $(date +%F) from OpenStreetMap ($REGION).
Map data (c) OpenStreetMap contributors, ODbL. Map picture: Protomaps.

  map.pmtiles          the map picture
  valhalla_tiles.tar   the road network for directions (Valhalla $VALHALLA_VERSION)
  places.db            search

Copy these three files to ~/maps on the Pi, then run nav/install-nav.sh there.
The work folder is only needed to build again; it can be deleted.
EOF

step "Done"
du -sh "$OUT/map.pmtiles" "$OUT/valhalla_tiles.tar" "$OUT/places.db"
echo "Copy map.pmtiles, valhalla_tiles.tar and places.db to ~/maps on the Pi (see $OUT/README.txt)."
