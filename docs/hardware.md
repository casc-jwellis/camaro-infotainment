# Hardware

## Bill of materials

### Already owned

| Part | Item | Notes |
|---|---|---|
| Computer | Raspberry Pi 5 (believed 4 GB; confirm with `free -h`) | 4 GB is enough for AGL + media playback |
| Cooling | Raspberry Pi 5 Active Cooler | Required; behind a dash gets hot |
| Storage | NVMe HAT + 1 TB NVMe SSD | Room for OS + large music/video library. Check the HAT leaves the DSI connector reachable and fits with the display ribbon |

### Chosen (to buy)

| Part | Choice | Key specs | Notes |
|---|---|---|---|
| Display | Waveshare **7-DSI-TOUCH-C** | 7" IPS, 1024x600, 400 cd/m², 5-point capacitive (I2C), DSI | Pi 5 / CM5 only. Powered from Pi 5V/GND pins. Short DSI ribbon, so the Pi mounts directly behind the screen. Needs a device-tree overlay (see below) |
| Control knob | LILYGO **T-Encoder-Pro** | ESP32-S3, 1.2" round AMOLED 390x390 touch, rotary + push, buzzer, vibration, USB-C | Custom firmware: shows up on the Pi as a USB keyboard/media-key device (volume, track, select) plus a serial link so the Pi can send now-playing info to its screen |
| Sound card | Creative **Sound Blaster Play! 3** | USB, 24-bit/96 kHz out, 24-bit/48 kHz mono mic in, 3.5 mm out + 3.5 mm mic + TRRS headset jack | USB Audio Class device, no driver needed. Line out to the amplifier; mic in for hands-free calls |

### Still needed

| Part | Suggested | Notes |
|---|---|---|
| Microphone | Wired electret car hands-free mic, 3.5 mm mono plug | Plugs into the Play! 3 mic jack; mount near the headliner/A-pillar, away from vents |
| Amplifier | 4-channel compact Class-D, 12V, with RCA/line inputs | 3.5 mm → RCA cable from the Play! 3 |
| Ground-loop isolator | 3.5 mm or RCA type | Fixes alternator whine if the amp and the Pi share a noisy ground |
| Bluetooth | Onboard for A2DP; USB adapter (well-supported chipset) if HFP calls are unreliable | |
| Power | 12V→5V 5A automotive buck converter + ignition-sense power controller | Must survive cranking dips and give a clean shutdown |

### Power budget (5V rail)

| Load | Approx. |
|---|---|
| Pi 5 under load | 2.5–3.0 A |
| 7-DSI-TOUCH-C (from GPIO 5V) | ~0.5 A |
| T-Encoder-Pro | ≤0.5 A |
| Play! 3 | ~0.1 A |
| NVMe SSD | 0.5–1.0 A |
| **Total** | **~4.5 A peak** → 5V 5A supply, `usb_max_current_enable=1` |

### Display bring-up notes

- Use the Pi 5's DSI1 connector (Waveshare's default) with the reversed 22-pin FFC that ships with the screen.
- Enable it with the Waveshare DSI panel overlay in `config.txt`; take the exact
  `dtoverlay=` line for the 7-DSI-TOUCH-C from Waveshare's wiki, and check the AGL kernel
  version includes that overlay.
- 1024x600 is landscape native, so no rotation is needed.

## Power design

```
Battery 12V (fused) ──► Power controller ──► 5V 5A buck ──► Pi 5 (USB-C or GPIO 5V)
Ignition/ACC 12V ─────► Power controller sense input
                         └─► GPIO signal to Pi: "key off" → Pi runs `shutdown -h now`
                             → controller cuts power after Pi halts (or after timeout)
```

- Fuse at the battery tap. Single, solid chassis ground shared by Pi, amp and screen.
- Add a ground-loop isolator on the line-out if you hear alternator whine.
- The display usually wants its own 12V (or 5V) feed, switched by the same controller.

## Fascia

Display and power controller placement will be driven by the custom fascia;
keep a removable service panel to reach the Pi's USB ports and the NVMe.
