# Hardware

## Bill of materials

### Already owned

| Part | Item | Notes |
|---|---|---|
| Computer | Raspberry Pi 5, 4 GB (confirmed) | 4 GB is enough for AGL + media playback |
| Cooling | Raspberry Pi 5 Active Cooler | Required; behind a dash gets hot |
| Storage | Pimoroni NVMe Base (mounts under the Pi, PCIe ribbon) + 1 TB NVMe SSD | Confirmed booting from NVMe (no SD card). Room for OS + large music/video library. Leaves the GPIO header free for the CAN HAT |

### Chosen (to buy)

| Part | Choice | Key specs | Notes |
|---|---|---|---|
| Display — **dev/bench only** (ordered) | 7" Touchscreen Monitor for Raspberry Pi with USB-C Port (Amazon B0HHHJ25K1; brand/model TBD) | 7" IPS, 1024x600, 300 cd/m², 800:1, 178°, 5-point capacitive (USB), HDMI + 2x USB-C (video/touch/power) | HDMI video from the Pi; touch + power over USB-C. No driver or overlay needed. Pi 5's USB-C is power-in only, so video must use the Pi's micro-HDMI (see below) |
| Control knob | LILYGO **T-Encoder-Pro** | ESP32-S3, 1.2" round AMOLED 390x390 touch, rotary + push, buzzer, vibration, USB-C | Custom firmware: shows up on the Pi as a USB keyboard/media-key device (volume, track, select) plus a serial link so the Pi can send now-playing info to its screen |
| Sound card | Creative **Sound Blaster Play! 3** | USB, 24-bit/96 kHz out, 24-bit/48 kHz mono mic in, 3.5 mm out + 3.5 mm mic + TRRS headset jack | USB Audio Class device, no driver needed. Line out to the amplifier; mic in for hands-free calls |

### Still needed

| Part | Suggested | Notes |
|---|---|---|
| Final display | TBD | For the car: sunlight readable (800–1000+ cd/m²), optically bonded, capacitive multitouch, wide temperature range, sized to the custom fascia. Prefer standard USB touch (HID) so no driver is needed |
| Roof antenna | Combo shark fin, e.g. Taoglas Raptor III **MA1290** (7-in-1: active GNSS, 2x 5G/4G MIMO, 2x dual-band Wi-Fi, active AM/FM) | Replaces the fender mast. Roof-mounted on the coupe (steel roof = good ground plane). Check connector types (likely FAKRA) and cable lengths on the datasheet before buying. Active AM/FM element needs 12V; GNSS needs bias power from the modem/receiver |
| AM/FM tuner (later) | RTL-SDR USB dongle to start; dedicated Si47xx-based tuner for better AM | Pi has no tuner. AGL has a radio app |
| LTE modem (later) | Quectel EG25-G (or similar) in an M.2/mini-PCIe-to-USB adapter, own 5V feed | Also provides GPS from the fin's GNSS element. Optional: phone hotspot covers internet for now |
| Backup camera | Weatherproof UVC USB camera, wide angle (~150–170°), good low light. Candidates: ELP waterproof dome **ELP-USBFHD05MT-DL170**; ELP 0.01 lux low-light fisheye in a sealed housing | Must say UVC / works on Linux (many "USB backup cams" are analog + adapter). Confirm the IP rating with the seller. No IR needed: the reverse lights light the scene |
| USB extension for camera | Active (repeater) USB 2.0 extension, or USB-over-Cat5/6 extender | Trunk-to-dash run is about the 5 m passive USB limit |
| Reverse signal input | Optocoupler module (12V in → 3.3V GPIO), inline fuse | Taps the reverse-light wire so the Pi switches to the camera view in reverse |
| CAN interface | 2-channel CAN add-on board for the Pi (e.g. Waveshare 2-CH CAN FD HAT, MCP2518FD; prefer the isolated version) | Channel 1: GM high-speed GMLAN (500 kbps, OBD pins 6/14), **listen-only**. Channel 2: spare. Kernel driver `mcp251xfd`. Sits on top of the Pi over the Active Cooler: check standoff height/clearance and leave room for airflow |
| Microphone | Wired electret car hands-free mic, 3.5 mm mono plug | Plugs into the Play! 3 mic jack; mount near the headliner/A-pillar, away from vents |
| Amplifier | 4-channel compact Class-D, 12V, with RCA/line inputs | 3.5 mm → RCA cable from the Play! 3 |
| Ground-loop isolator | 3.5 mm or RCA type | Fixes alternator whine if the amp and the Pi share a noisy ground |
| Bluetooth | Onboard for A2DP; USB adapter (well-supported chipset) if HFP calls are unreliable | |
| Power | 12V→5V 5A automotive buck converter + ignition-sense power controller | Must survive cranking dips and give a clean shutdown |

### Power budget (5V rail)

| Load | Approx. |
|---|---|
| Pi 5 under load | 2.5–3.0 A |
| 7" HDMI display (5V over USB-C) | ~0.5–1.0 A (measure) |
| T-Encoder-Pro | ≤0.5 A |
| Play! 3 | ~0.1 A |
| NVMe SSD | 0.5–1.0 A |
| **Total** | **~4.5–5 A peak** → 5V 5A supply (consider 6A+), `usb_max_current_enable=1` |

### Display bring-up notes

- **Video:** Pi 5 micro-HDMI (HDMI0, the port next to the USB-C power jack) → display's HDMI port.
  Use a short micro-HDMI-to-HDMI cable; a right-angle micro-HDMI end puts less strain on the
  Pi's connector, and the cable should be clamped so road vibration can't work it loose.
- **Touch:** a Pi USB-A port → the display's USB-C port that carries touch (check the manual for
  which one). It appears as a standard USB multitouch device; no driver needed.
- **Power:** feed the display's 5V straight from the 5V converter rather than through the Pi's
  USB ports, so the screen doesn't eat into the Pi's 1.6 A USB budget. Do the same on the
  bench (see Bench power below).
- The Pi's own USB-C port does **not** output video, so the display's single-cable USB-C mode
  won't work with the Pi.
- 1024x600 is landscape native, so no rotation is needed. If the Pi picks the wrong mode, force
  it with `video=HDMI-A-1:1024x600@60` on the kernel command line.
- HDMI audio from the display is not used; audio goes through the Play! 3.

### Bench power

- **Use the official Raspberry Pi 27W USB-C supply (5.1V / 5A).** Generic USB-C PD chargers,
  even 140W ones, give at most 5V/3A and regulate to 5.0V. First bench boot on a 140W charger
  read 4.84V (`vcgencmd pmic_read_adc EXT5V_V`) and `get_throttled` = `0x50000`
  (undervoltage + throttling occurred since boot) with the display and NVMe powered through the Pi.
- Power the display from its own USB-C supply; only HDMI and the touch USB go to the Pi.
  Confirmed: with the display on its own supply, the same 140W charger gives `get_throttled` = `0x0`.
  **But** under AGL the touch controller did not enumerate at all while the display had its own
  charger; unplugging the charger brought touch back (and the Pi rebooted on the unplug, likely
  a brownout as the screen's load moved onto the Pi). The screen's manual confirms it: one USB-C port is marked "when the
  USB touch cable is connected, power can only be supplied through this interface". So with
  this dev screen, touch needs the screen powered over the same USB cable that goes to the Pi, which means the Pi needs the
  **official 27W supply** for the bench. For the car, plan on a USB power-injection cable
  (5V from the converter, data from the Pi; its host end must not connect VBUS, so the converter
  can't backfeed the Pi's USB port) or a final screen with separate power and touch.
- Check with `vcgencmd get_throttled` after a boot and some load: `0x0` is good.
- Don't use `PSU_MAX_CURRENT=5000` to hide the warning on a supply that can't really do 5A.

## Power design

```
Battery 12V (fused) ──► Power controller ──► 5V 5A buck ──► Pi 5 (USB-C or GPIO 5V)
Ignition/ACC 12V ─────► Power controller sense input
                         └─► GPIO signal to Pi: "key off" → Pi runs `shutdown -h now`
                             → controller cuts power after Pi halts (or after timeout)
```

- Fuse at the battery tap. Single, solid chassis ground shared by Pi, amp and screen.
- The HDMI and USB cables also connect the Pi and the display grounds; power both from the same 5V converter to avoid a ground loop.
- Add a ground-loop isolator on the line-out if you hear alternator whine.
- The display usually wants its own 12V (or 5V) feed, switched by the same controller.

## Fascia

Display and power controller placement will be driven by the custom fascia;
keep a removable service panel to reach the Pi's USB ports and the NVMe.
