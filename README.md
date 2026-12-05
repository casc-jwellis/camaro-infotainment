# camaro-infotainment

Infotainment system for a 1967 Camaro, built on **Automotive Grade Linux (AGL)**
running on a **Raspberry Pi 5**.

## Goals

- Touch screen interface in a custom fascia
- Bluetooth music streaming (A2DP/AVRCP) from a phone
- Hands-free calls (HFP) with echo cancellation
- Local music and video playback from onboard storage

## Layout

| Path | What |
|---|---|
| `meta-camaro/` | Yocto layer with our additions to AGL (packages, audio and Bluetooth config, Pi boot config) |
| `conf/local.conf.append` | Build settings appended to the AGL build's `local.conf` |
| `scripts/setup-build.sh` | Fetches AGL and prepares a Pi 5 build |
| `docs/build.md` | How to build and flash |
| `docs/hardware.md` | Parts list, power and wiring notes |
| `docs/roadmap.md` | Plan and progress |
| `docs/vehicle.md` | The car: drivetrain, modules, CAN network, open decisions |
| `docs/body-controller.md` | Custom ESP32 body controller: windows, locks, keyless entry/start |
| `ui/camaro_hmi/` | Landscape Flutter UI (mock data for now); screenshots in `docs/ui/` |
| `knob/` | Firmware for the T-Encoder-Pro control knob (USB serial, round status screen), PlatformIO |
| `docs/decisions.md` | Decisions and notes from planning (compute, display, volume, fascia printing, etc.) |

See `docs/build.md` to get started.
