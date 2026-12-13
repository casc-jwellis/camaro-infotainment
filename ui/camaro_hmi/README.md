# Camaro HMI

Landscape infotainment UI for the '67 Camaro: Flutter, laid out for a 1024x600 screen and scaled
to whatever screen it runs on. Flutter version matches AGL Vimba's engine (**3.38.3**) so the app
can go into our AGL build (roadmap step 4).

Screenshots: [`docs/ui/`](../../docs/ui/).

## Screens

| Page | What's there |
|---|---|
| Home | Big clock, now playing, engine summary (speed, rpm, gear, coolant, oil, battery), call back the last call, phone, camera |
| Map | Offline US map, search (addresses, towns, streets, places; gas/food/… nearby; recent destinations), route preview, turn-by-turn with re-routing, demo drive. Needs the maps and services from `nav/` (see nav/README.md) |
| Media | Phone (Bluetooth) / Library / Video sources, now playing, up-next list, volume. Video pauses above 3 mph |
| Phone | Recents/Favorites/Contacts, contact search (A–Z keyboard: word starts, accents ignored; digits search numbers), keypad, call screen (answer/decline, mute, minimise to a status-bar pill) |
| Vehicle | 7 gauges + gear for the L99/6L80, trouble codes |
| Camera | Live USB backup camera (mirrored) with guide lines; goes full screen automatically in reverse |
| Settings | Accent color from 1967 paint colors, brightness, balance/fade/bass/treble, 24 h clock, Bluetooth, bench simulation (reverse, incoming call) |

**Bluetooth music is real** on Linux (Raspberry Pi OS and AGL): `BluezPlayer` follows the phone's
AVRCP player through BlueZ on D-Bus: title, artist, album, length, position, play/pause, next/previous
and phone volume (AVRCP absolute volume). Seeking isn't available over Bluetooth. 
**Hands-free calls are real** on Linux too (`OfonoPhoneService`): incoming call screen with
answer/decline, dialing from the keypad or recents, hang up, mute (mutes the microphone in PipeWire
with `wpctl`), keypad tones during a call, call-waiting answer (holds the first call), and a recents
list of calls made through the car. Phone name and battery come from BlueZ. If the phone reconnects for music only, the app asks it
for the hands-free link. It uses the oFono D-Bus
API, which both back ends implement:

| System | Service | Bus |
|---|---|---|
| Raspberry Pi OS | PipeWire 1.4+ telephony, `org.pipewire.Telephony` at `/org/pipewire/Telephony` | session |
| AGL | oFono, `org.ofono` at `/` (HFP modem is powered/onlined automatically) | system |

The app tries PipeWire first, then oFono, and keeps retrying until one answers. Contacts and call
history come from the phone over PBAP (BlueZ obexd, session bus) – see "Contacts on the Pi".

Run with `CAMARO_MOCK=1` to use fake data instead. Everything else is still **mock** (`lib/services/*`:
`Mock*Service`). Each service is an abstract class so
the real versions can be dropped in without touching the screens:

| Service | Real source in the AGL build |
|---|---|
| `VehicleService` | KUKSA.val databroker, fed from GMLAN via the CAN HAT (listen-only) |
| `MediaService` | BlueZ A2DP/AVRCP (phone) **done**; MPD (library), GStreamer (video) to do |
| `PhoneService` | HFP via PipeWire telephony (Pi OS) / oFono (AGL), PBAP contacts and call history via obexd **done** |
| reverse signal | GPIO from the reverse-light optocoupler |

## Rotary knob

The LILYGO T-Encoder-Pro (firmware in `knob/`) reports over its USB serial port, which the app
reads (`lib/services/serial_knob.dart`, found as `/dev/serial/by-id/*Camaro_Knob*`, or set
`CAMARO_KNOB`; reconnects when re-plugged; logs the knob's firmware version as `Knob: firmware ...`):

| Knob | Action |
|---|---|
| Swipe up / down (knob screen) | Changes what a turn adjusts: volume → EQ preset → balance → screen brightness → knob brightness (and back). Goes back to volume after 10 s without use. Not during calls; swipe down while ringing declines |
| Swipe right / left (knob screen) | Next / previous track |
| Tap (knob screen) | Mutes / unmutes the music (the speakers; a call or turning the volume unmutes); during a call, mutes / unmutes the microphone |
| Turn | Volume of what's playing, with a volume bar on screen: during a call the call volume (16 steps: PipeWire `AudioGateway1.SpeakerVolume` / oFono `CallVolume`; where PipeWire has neither, e.g. Raspberry Pi OS, the volume of the call audio node itself via `pw-dump` + `wpctl`), otherwise the music (same as the Media slider) |
| Press | Play/pause; answers an incoming call; hangs up during a call |
| Hold | Hangs up / declines a call |

**Brightness:** the 7" HDMI screen's backlight can't be set from the Pi, so the app dims itself
with a black layer (Settings > Display > Screen, or the knob; never below 10%). The knob's own
brightness and its buzzer click for swipes and taps are in Settings > Display too. These settings,
with EQ, balance and fade, are saved in `~/.config/camaro-hmi/settings.json` (formerly
`audio.json`, still read if `settings.json` doesn't exist yet).

**EQ presets and balance** (Settings > Audio, or the knob): Flat, Bass Boost, Rock, Pop, Vocal,
Jazz, Classical, Loudness, Treble Boost; turning the knob on the EQ screen applies each preset as
you pass it. Applied by PipeWire (`pi/pipewire/60-camaro-eq.conf`: five EQ bands and a level per
channel, a WirePlumber 0.5 smart filter in front of the sound card) and saved with the other settings. Install it once on the Pi with `pi/install-audio.sh`
(restarts PipeWire; undo with `--remove`). Fade needs a sound card with separate front and rear
outputs, so it's greyed out with the stereo Play! 3.

The music volume and the call volume are remembered separately
(`lib/services/volume_memory.dart`, saved in `~/.config/camaro-hmi/volume.json`, so they survive
restarts of the Pi and the knob). Each is put back when its mode returns: the music volume when a
call ends, at start-up and when the phone's music reconnects; the call volume when a call starts.
Phones change volumes on their own around calls and reconnects, so for 10 s after each of those
the remembered value is put back if it drifts; turning the knob or moving the slider ends that
early, and from then on changes are remembered.

The app keeps the knob's own screen showing what a press will do and the volume a turn changes
(`mode media|ring|call`, `vol N`, `accent RRGGBB`, `show ...`, `muted on|off`, `bright N`,
`click on|off` over the same serial port; firmware 1.6): the
speaker with a music volume arc in the accent color, the pulsing green Answer button while ringing,
the red Hang up button during a call.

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

Environment switches: `CAMARO_FULLSCREEN=1`, `CAMARO_HIDE_CURSOR=1`, `CAMARO_MOCK=1` (fake data),
`CAMARO_CAMERA=/dev/videoN` (pick a camera), `CAMARO_CAMERA_SIZE=640x480` (default 1280x720).

Harmless console messages on Raspberry Pi OS: `Atk-CRITICAL ... atk_socket_embed: assertion
'plug_id != NULL' failed` (GTK accessibility bridge; silence with `NO_AT_BRIDGE=1`) and
`Gdk-Message: Unable to load from the cursor theme` (desktop cursor theme lookup).

Checks: `flutter analyze` and `flutter test`:
- `smoke_test.dart` opens every page at 1024x600, runs a call and reverse; fails on any layout overflow.
- `pbap_test.dart` parses Android-style vCards (2.1 quoted-printable, 3.0 folding, call history) and
  loads contacts/history from a fake obexd, including refused access and obexd missing.
- `camera_test.dart` checks the MJPEG splitter and runs the camera on an ffmpeg test pattern,
  including falling back when a way of reading the camera fails.
- `ofono_phone_test.dart` runs calls against fake PipeWire and oFono telephony services (PipeWire's
  own API: incoming, answer, mute, tones, missed, dial out, call waiting, call in progress at
  start-up, service restart; oFono: modem power-up).
- `bluez_player_test.dart` runs the Bluetooth player against a fake BlueZ "phone" on a private
  D-Bus daemon (needs `dbus-daemon`; skipped otherwise).

### Calls on the Pi

Check that PipeWire's call service has the phone, while it's connected:

```bash
busctl --user call org.pipewire.Telephony /org/pipewire/Telephony org.freedesktop.DBus.ObjectManager GetManagedObjects
```

A `/org/pipewire/Telephony/agN` entry (`a{oa{sa{sv}}} 1 ...`) means the phone is there for calls; the
app uses this PipeWire API. `a{oa{sa{sv}}} 0` means it's connected for music only. The app then asks the phone for the hands-free link by itself
every 10 s; by hand it's `bluetoothctl connect <phone address> 0000111f-0000-1000-8000-00805f9b34fb`.
If that's refused, allow **Phone calls** for the Pi in the phone's Bluetooth settings. Also make sure
the phone is trusted (`bluetoothctl trust <phone address>`) so it reconnects fully on its own.
`busctl tree` does **not** show the phone (PipeWire doesn't list it for introspection), so don't
use it to check. If the service is missing entirely, check `pipewire --version` (needs 1.4+).

### Backup camera on the Pi

Any USB (UVC) webcam. The app reads it through **ffmpeg** (`sudo apt install ffmpeg` if
`ffmpeg -version` says it's missing) as Motion-JPEG: it uses the camera's own MJPEG when it has
it, otherwise ffmpeg encodes it. The camera runs only while the Camera page or the reverse view is
on screen, and for 30 s after, so backing in and out is instant. The picture is mirrored like a
real backup camera (Mirror switch on the Camera page).

Camera found: `ls /dev/v4l/by-id/` lists `usb-...-video-index0`; the app uses the first one.
Its sizes and formats: `v4l2-ctl -d /dev/video0 --list-formats-ext` (from `v4l-utils`). If the
picture is slow, try `CAMARO_CAMERA_SIZE=640x480`. Problems show on the Camera page and in
`~/.cache/camaro-hmi.log` lines starting with `Camera:`.

### Contacts on the Pi

The Phone page's **Contacts** tab, **Recents** (the phone's own call history) and caller names come
from the phone over Bluetooth PBAP, through BlueZ's **obexd** (`sudo apt install bluez-obexd` if
the Contacts tab says it's missing). The first time, the phone asks to share contacts and call
history: allow it (Android: Settings → Connected devices → the Pi → **Contacts and call history**).
**Favorites** are the phone's starred contacts if it shares them, otherwise the most called numbers.
Loaded when the phone connects, call history again a few seconds after each call. Log lines start
with `Phonebook:`.

### Bluetooth on the Pi

Pair and connect the phone first (desktop Bluetooth menu, or `bluetoothctl`), start music on the
phone, then start the app: the Media page shows the phone's track. If the app says "Bluetooth
unavailable", check `systemctl status bluetooth`. If play/pause does nothing, check the user is in
the `bluetooth` group: `groups`.
