# Camaro HMI

Landscape infotainment UI for the '67 Camaro: Flutter, laid out for a 1024x600 screen and scaled
to whatever screen it runs on. Flutter version matches AGL Vimba's engine (**3.38.3**) so the app
can go into our AGL build (roadmap step 4).

Screenshots: [`docs/ui/`](../../docs/ui/).

## Screens

| Page | What's there |
|---|---|
| Home | Big clock, now playing, engine summary (speed, rpm, gear, coolant, oil, battery), quick-dial, phone, camera |
| Media | Phone (Bluetooth) / Library / Video sources, now playing, up-next list, volume. Video pauses above 3 mph |
| Phone | Recents/Favorites, keypad, call screen (answer/decline, mute, minimise to a status-bar pill) |
| Vehicle | 7 gauges + gear for the L99/6L80, trouble codes |
| Camera | Backup camera view with guide lines; goes full screen automatically in reverse |
| Settings | Accent color from 1967 paint colors, brightness, balance/fade/bass/treble, 24 h clock, Bluetooth, bench simulation (reverse, incoming call) |

**Bluetooth music is real** on Linux (Raspberry Pi OS and AGL): `BluezPlayer` follows the phone's
AVRCP player through BlueZ on D-Bus: title, artist, album, length, position, play/pause, next/previous
and phone volume (AVRCP absolute volume). Seeking isn't available over Bluetooth. Run with
`CAMARO_MOCK=1` to use fake data instead. Everything else is still **mock** (`lib/services/*`:
`Mock*Service`). Each service is an abstract class so
the real versions can be dropped in without touching the screens:

| Service | Real source in the AGL build |
|---|---|
| `VehicleService` | KUKSA.val databroker, fed from GMLAN via the CAN HAT (listen-only) |
| `MediaService` | BlueZ A2DP/AVRCP (phone) **done**; MPD (library), GStreamer (video) to do |
| `PhoneService` | BlueZ HFP + oFono, PBAP for contacts and recents |
| reverse signal | GPIO from the reverse-light optocoupler |

## Rotary knob

The LILYGO T-Encoder-Pro will act as a USB keyboard: turn = Tab / Shift+Tab (moves focus),
press = Enter, long press = Escape (back to Home). The UI already handles these keys.

## Run it

On a PC (Linux, Windows or macOS) with Flutter 3.38.3:

```bash
flutter run -d linux     # or -d chrome, -d windows, -d macos
```

On the Pi under Raspberry Pi OS (on the NVMe), once:

```bash
sudo apt install -y git curl clang cmake ninja-build pkg-config libgtk-3-dev
git clone -b 3.38.3 --depth 1 https://github.com/flutter/flutter.git ~/flutter
echo 'export PATH="$HOME/flutter/bin:$PATH"' >> ~/.bashrc && source ~/.bashrc
```

then from this folder:

```bash
flutter build linux --release
CAMARO_FULLSCREEN=1 build/linux/arm64/release/bundle/camaro_hmi
```

### Start at boot (car mode)

Once, on the Pi (after building):

```bash
pi/install-autostart.sh
sudo reboot
```

This adds a desktop autostart entry (and a "Camaro" menu entry), sets the Pi to boot to the desktop
with auto-login, and turns screen blanking off. At boot `pi/camaro-hmi.sh` starts the app full
screen with the mouse pointer hidden and restarts it if it crashes (it gives up after 5 crashes in a
row at start-up). **Settings > Exit to desktop** (or Alt+F4) closes it on purpose and it stays closed;
start it again from the menu. Log: `~/.cache/camaro-hmi.log`. Undo with
`pi/install-autostart.sh --remove`.

After `git pull` + `flutter build linux --release`, the next start uses the new build.

Environment switches: `CAMARO_FULLSCREEN=1`, `CAMARO_HIDE_CURSOR=1`, `CAMARO_MOCK=1` (fake data).

Harmless console messages on Raspberry Pi OS: `Atk-CRITICAL ... atk_socket_embed: assertion
'plug_id != NULL' failed` (GTK accessibility bridge; silence with `NO_AT_BRIDGE=1`) and
`Gdk-Message: Unable to load from the cursor theme` (desktop cursor theme lookup).

Checks: `flutter analyze` and `flutter test`:
- `smoke_test.dart` opens every page at 1024x600, runs a call and reverse; fails on any layout overflow.
- `bluez_player_test.dart` runs the Bluetooth player against a fake BlueZ "phone" on a private
  D-Bus daemon (needs `dbus-daemon`; skipped otherwise).

### Bluetooth on the Pi

Pair and connect the phone first (desktop Bluetooth menu, or `bluetoothctl`), start music on the
phone, then start the app: the Media page shows the phone's track. If the app says "Bluetooth
unavailable", check `systemctl status bluetooth`. If play/pause does nothing, check the user is in
the `bluetooth` group: `groups`.
