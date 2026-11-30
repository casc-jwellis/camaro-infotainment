# Hardware

## Bill of materials (draft)

| Part | Choice | Notes |
|---|---|---|
| Computer | Raspberry Pi 5 (8 GB) | Active cooler required; behind a dash gets hot |
| Storage | NVMe SSD via M.2 HAT (256 GB+) | More robust than SD; holds the music/video library |
| Display | 10.1" 1280x800 IPS, capacitive USB touch, HDMI, 800–1000 nits | Landscape native; optically bonded if possible |
| Audio out | I2S DAC HAT (e.g. HiFiBerry DAC+) or USB DAC | Line-out to amplifier |
| Amplifier | 4-channel compact Class-D, 12V | Feeds new speakers |
| Microphone | USB mic or 3.5mm mic on a USB sound card | Mount near the headliner/A-pillar, away from vents |
| Bluetooth | Onboard for A2DP; USB adapter (well-supported chipset) if HFP calls are unreliable | |
| Power | 12V→5V 5A automotive buck converter + ignition-sense power controller | Must survive cranking dips and give a clean shutdown |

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
