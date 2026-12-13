#!/bin/bash
# Sets up navigation on the Pi: the GPS (gpsd), the clock from GPS (chrony), and two small
# services the radio app asks for directions and search:
#   camaro-valhalla  directions  http://127.0.0.1:8002  (Valhalla, from ~/maps/valhalla_tiles.tar)
#   camaro-places    search      http://127.0.0.1:8003  (places_service.py, from ~/maps/places.db)
#
#   nav/install-nav.sh [MAPS_DIR]    default ~/maps (a different folder gets a ~/maps link)
#   nav/install-nav.sh --remove      stops and removes the two services (gpsd and chrony stay)
#
# The maps come from build-maps.sh on a PC. Without them the GPS and clock still get set up.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
VALHALLA_VERSION=3.9.3 # the same as build-maps.sh
APP_DIR="$HOME/.local/share/camaro-nav"
UNITS="$HOME/.config/systemd/user"

if [ "${1:-}" = "--remove" ]; then
  systemctl --user disable --now camaro-valhalla camaro-places 2>/dev/null || true
  rm -f "$UNITS/camaro-valhalla.service" "$UNITS/camaro-places.service"
  systemctl --user daemon-reload
  echo "Removed the navigation services (maps in ~/maps and $APP_DIR are left alone)."
  exit 0
fi

MAPS="${1:-$HOME/maps}"
MAPS="$(mkdir -p "$MAPS" && cd "$MAPS" && pwd)"
if [ "$MAPS" != "$HOME/maps" ]; then
  if [ -e "$HOME/maps" ] && [ ! -L "$HOME/maps" ]; then
    echo "~/maps already exists and isn't a link; move it or copy the maps into it." >&2
    exit 1
  fi
  ln -sfn "$MAPS" "$HOME/maps"
  echo "Linked ~/maps -> $MAPS"
fi

echo "== GPS (gpsd) and clock (chrony)"
sudo apt-get install -y gpsd gpsd-clients chrony python3-venv curl
# gpsd finds a USB GPS by itself when it's plugged in, and keeps reading it (-n) so the first
# fix after start-up is quick.
sudo tee /etc/default/gpsd >/dev/null <<'EOF'
# Camaro radio (nav/install-nav.sh): USB GPS receivers are found automatically.
START_DAEMON="true"
USBAUTO="true"
DEVICES=""
GPSD_OPTIONS="-n"
EOF
# The car has no internet most of the time, and the Pi's clock stops while it's off: set the
# clock from the GPS, jumping straight to the right time instead of creeping towards it.
sudo mkdir -p /etc/chrony/conf.d
sudo tee /etc/chrony/conf.d/camaro-gps.conf >/dev/null <<'EOF'
# Camaro radio (nav/install-nav.sh): time from the GPS through gpsd.
refclock SHM 0 refid GPS precision 1e-1 offset 0.1 delay 0.2 poll 3 trust
makestep 1 -1
EOF
sudo systemctl enable --now gpsd.socket
sudo systemctl restart gpsd.socket gpsd 2>/dev/null || true
sudo systemctl restart chrony

echo "== Directions (Valhalla $VALHALLA_VERSION) and search"
mkdir -p "$APP_DIR" "$UNITS"
if [ ! -x "$APP_DIR/venv/bin/valhalla_service" ] || ! "$APP_DIR/venv/bin/pip" show pyvalhalla 2>/dev/null | grep -q "^Version: $VALHALLA_VERSION$"; then
  python3 -m venv "$APP_DIR/venv"
  "$APP_DIR/venv/bin/pip" install --quiet "pyvalhalla==$VALHALLA_VERSION"
fi
cp "$HERE/places_service.py" "$HERE/build_places.py" "$APP_DIR/"
PATH="$APP_DIR/venv/bin:$PATH" valhalla_build_config \
  --mjolnir-tile-dir "$MAPS/valhalla_tiles" \
  --mjolnir-tile-extract "$MAPS/valhalla_tiles.tar" \
  --mjolnir-admin "" \
  --mjolnir-timezone "" \
  --httpd-service-listen "tcp://127.0.0.1:8002" >"$APP_DIR/valhalla.json"

cat >"$UNITS/camaro-valhalla.service" <<EOF
[Unit]
Description=Camaro radio: directions (Valhalla)
ConditionPathExists=$MAPS/valhalla_tiles.tar

[Service]
Environment=PATH=$APP_DIR/venv/bin:/usr/bin:/bin
ExecStart=$APP_DIR/venv/bin/valhalla_service $APP_DIR/valhalla.json 2
Restart=on-failure
RestartSec=5
Nice=5

[Install]
WantedBy=default.target
EOF
cat >"$UNITS/camaro-places.service" <<EOF
[Unit]
Description=Camaro radio: place search
ConditionPathExists=$MAPS/places.db

[Service]
ExecStart=/usr/bin/python3 $APP_DIR/places_service.py $MAPS/places.db
Restart=on-failure
RestartSec=5
Nice=5

[Install]
WantedBy=default.target
EOF
# Keep the services running without anyone logged in (and before the desktop starts).
sudo loginctl enable-linger "$USER"
systemctl --user daemon-reload
systemctl --user enable camaro-valhalla camaro-places
systemctl --user restart camaro-valhalla camaro-places

echo "== Check"
for f in map.pmtiles valhalla_tiles.tar places.db; do
  if [ -f "$MAPS/$f" ]; then echo "  $f: $(du -h "$MAPS/$f" | cut -f1)"; else echo "  $f: missing (copy it from build-maps.sh's folder)"; fi
done
sleep 3
curl -fs http://127.0.0.1:8002/status >/dev/null && echo "  directions: running" || echo "  directions: not running (maps missing? journalctl --user -u camaro-valhalla)"
curl -fs http://127.0.0.1:8003/status >/dev/null && echo "  search: running" || echo "  search: not running (maps missing? journalctl --user -u camaro-places)"
if timeout 3 gpspipe -w -n 5 2>/dev/null | grep -q '"class":"DEVICE"'; then
  echo "  GPS: connected (cgps shows the satellites; the first fix outdoors can take a few minutes)"
else
  echo "  GPS: not plugged in yet (gpsd picks it up when it is)"
fi
echo "Restart the radio app to use the maps."
