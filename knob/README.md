# Camaro knob firmware

Firmware for the LILYGO **T-Encoder-Pro** (ESP32-S3) control knob. One USB cable to the Pi
powers it and carries everything.

## What it does

The knob reports over its **USB serial port** (`/dev/ttyACM0`, or
`/dev/serial/by-id/usb-Camaro_HMI_Camaro_Knob_*`): `turn +1` / `turn -1` per click, `press`, and
`hold` (0.7 s). It answers `ping` with its version. The Camaro HMI reads these and uses the knob
for **volume** (press = play/pause, answer a call, or hang up; hold = hang up); see
`ui/camaro_hmi/README.md`.

The round screen shows what a press will do, with the app's own icons, and the volume a turn
changes as an arc around the edge (music only; the call volume shows on the Pi's screen). The app sends `mode media|ring|call` when the phone changes
state, `vol 0`..`vol 100` (or `vol -`: no volume control) when the volume changes, and
`accent RRGGBB` (its paint color); all three again when the knob reconnects:

| Mode | Screen | Press |
|---|---|---|
| `media` (normal, and at power-up) | Speaker (volume up / down / off, as in the app's volume bar), music volume arc in the accent color | Play/pause |
| `ring` (phone ringing) | The app's green Answer button, pulsing | Answer |
| `call` (dialing or in a call) | The app's red Hang up button | Hang up |

**Touch screen:** swipes are sent as `swipe up|down|left|right` and quick light touches as `tap`.
A press or a turn of the knob also touches the screen, so a touch during either is ignored. The
buzzer ticks for each swipe and tap (they have no physical click), unless the app sends `click off`
(Settings > Display > Knob touch click). The app uses swipe up / down to change
what a turn adjusts, and sends `show volume`, `show eq PRESET COUNT G1,G2,G3,G4,G5 NAME` or
`show balance -100..100`, `show brightness 0..100` (the Pi's screen) or `show knob 0..100` (this
screen) for the knob to draw: the volume screen above; the EQ preset as five bars
(its curve), its name and dots for its place in the list; balance as an arc across the top with a
dot and "Center" / "20% L"; brightness as the brightness or knob icon with an arc. `muted on|off`
shows the volume icon crossed out with a grey arc (music muted), or a mic-off badge on the Hang up
button (microphone muted). `bright 10..100` sets this screen's brightness. At start-up the knob reports its touch chip (`touch: CST816`, logged
by the app as `Knob: touch: ...`); the early boards' CHSC5816 isn't supported yet. Touch settings
(minimum swipe length, `ROTATION`) are at the top of `src/touch.cpp`.

The icons are Flutter's Material icons, rendered into `src/icons.h` (and the app's font,
Roboto Medium, into `src/font.h`) by `tools/make_icons.py` (needs Pillow; pass the path to
Flutter's `bin/cache/artifacts/material_fonts`) to change or add one.

AMOLED screens burn in, so the speaker screen dims to a low glow after 10 s without the knob
being touched (the call screen dims part way), and the picture moves a few pixels every minute.
Turning or pressing the knob, or a new mode, brings it back to full brightness. Screen settings
are at the top of `src/screen.cpp` (`ROTATION` turns the picture if the knob is mounted turned;
brightness levels; timings). The screen is driven with Arduino_GFX (`Arduino_CO5300`); the earliest
T-Encoder-Pro boards used an SH8601 screen, which takes the same commands. If the screen stays black
on yours, say so.

Settings at the top of `src/main.cpp`: `REVERSE` (turn direction), `HALF_STEP` (on for this
knob: it rests twice per quadrature cycle), `HOLD_MS`, `CLICK_SOUND` (buzzer tick), and
`KEYBOARD` (off; on = also act as a USB keyboard: turn = Tab / Shift+Tab, press = Enter,
hold = Escape, for moving around the app).

Pins are in `src/pins.h` (from LILYGO's `pin_config.h`). The board's vibration motor pin isn't
published, so it isn't used.

## Build and flash from the Pi

Once, install PlatformIO:

```bash
python3 -m venv ~/.pio-venv && ~/.pio-venv/bin/pip install platformio
```

Then, with the knob plugged into the Pi (if the upload says the port is busy, exit the HMI first:
Settings → Exit to desktop):

```bash
cd ~/camaro-infotainment/knob && ~/.pio-venv/bin/pio run -t upload
```

The first build downloads the ESP32 compiler (a few hundred MB) and takes several minutes; later
builds take under a minute.

**If the upload can't connect:** unplug the knob, **hold the knob pressed down** (the press is
the chip's BOOT pin) while plugging it back in, release, and upload again. Unplug and replug
afterwards to start the new firmware. The same trick recovers the knob from any broken firmware.

Note: the knob held down while the car powers up starts it in download mode (knob dead until
it's unplugged/replugged or the power cycles).

## Check it

```bash
ls /dev/serial/by-id/
```

shows `usb-Camaro_HMI_Camaro_Knob_...`. (Plain `lsusb` names devices from its own ID list, so it
still says "Espressif".) To watch the knob's log, turn off the terminal's
echo first, or it bounces the knob's output back to it:

```bash
stty -F /dev/ttyACM0 raw -echo && cat /dev/ttyACM0
```
