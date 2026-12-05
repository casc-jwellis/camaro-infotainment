# Camaro knob firmware

Firmware for the LILYGO **T-Encoder-Pro** (ESP32-S3) control knob. One USB cable to the Pi
powers it and carries everything.

## What it does (step 1)

The knob is a **USB keyboard** for the Camaro HMI:

| Knob | Key | In the app |
|---|---|---|
| Turn right | Tab | Next button |
| Turn left | Shift+Tab | Previous button |
| Press | Enter | Press the highlighted button |
| Hold (0.7 s) | Escape | Back to Home |

It's also a **USB serial port** (`/dev/ttyACM0`) that logs each turn / press and answers `ping`.
Step 2 uses it to show now-playing, the clock and callers on the round screen; until then the
screen stays off.

Settings at the top of `src/main.cpp`: `REVERSE` (turn direction), `HALF_STEP` (if one click
moves two places, or two clicks one), `HOLD_MS`, `CLICK_SOUND` (buzzer tick).

Pins are in `src/pins.h` (from LILYGO's `pin_config.h`). The board's vibration motor pin isn't
published, so it isn't used.

## Build and flash from the Pi

Once, install PlatformIO:

```bash
python3 -m venv ~/.pio-venv && ~/.pio-venv/bin/pip install platformio
```

Then, with the knob plugged into the Pi:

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
grep -A1 -i 'camaro' /proc/bus/input/devices
```

shows `Camaro HMI Camaro Knob` as an input (keyboard) device. (Plain `lsusb` names devices from
its own ID list, so it still says "Espressif".) To watch the knob's log, turn off the terminal's
echo first, or it bounces the knob's output back to it:

```bash
stty -F /dev/ttyACM0 raw -echo && cat /dev/ttyACM0
```
