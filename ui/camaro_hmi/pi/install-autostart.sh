#!/bin/bash
# Makes the Camaro UI start full screen when the Pi boots (Raspberry Pi OS desktop).
#   ./install-autostart.sh           install
#   ./install-autostart.sh --remove  go back to a normal desktop at boot
set -e

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAUNCH="$HERE/camaro-hmi.sh"
APP="$HERE/../build/linux/arm64/release/bundle/camaro_hmi"
AUTOSTART="$HOME/.config/autostart/camaro-hmi.desktop"
MENU="$HOME/.local/share/applications/camaro-hmi.desktop"

if [ "${1:-}" = "--remove" ]; then
  rm -f "$AUTOSTART"
  echo "Autostart removed. The app is still in the desktop menu (Camaro)."
  echo "Screen blanking is still off; turn it back on in raspi-config > Display if you want it."
  exit 0
fi

chmod +x "$LAUNCH"
mkdir -p "$(dirname "$AUTOSTART")" "$(dirname "$MENU")"

entry() {
  cat <<EOD
[Desktop Entry]
Type=Application
Name=Camaro
Comment=Camaro infotainment
Exec=$LAUNCH
Icon=media-playback-start
Terminal=false
Categories=AudioVideo;
EOD
}
entry > "$AUTOSTART"
entry > "$MENU"
echo "Autostart:   $AUTOSTART"
echo "Menu entry:  $MENU (Camaro, to start it again by hand)"

if command -v raspi-config >/dev/null; then
  echo "Setting boot to desktop with auto-login, and turning screen blanking off (needs sudo)..."
  sudo raspi-config nonint do_boot_behaviour B4
  sudo raspi-config nonint do_blanking 1
fi

if [ ! -x "$APP" ]; then
  echo
  echo "NOTE: the app isn't built yet. Build it before rebooting:"
  echo "  cd $(cd "$HERE/.." && pwd) && flutter build linux --release"
fi
echo
echo "Done. Reboot to try it: sudo reboot"
