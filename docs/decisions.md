# Decisions and notes

Things decided or discussed that aren't covered in the other docs.

## Head unit

- **Software:** AGL on Raspberry Pi 5. Bench-test hardware on Raspberry Pi OS first, then a
  prebuilt AGL image, then our own build (build machine not chosen yet).
- **Compute:** develop on the Pi 5 (4 GB) already owned. A **CM5 (8 GB, eMMC) + carrier board** is
  an option for the final install: pick a carrier with 12 V-friendly power, NVMe, the final
  display's interface and fascia-friendly mounting.
- **Display:** the 7" 1024x600 HDMI/USB-C screen is for development only. The final screen should be
  sunlight readable (800–1000+ cd/m²) and sized to the fascia; the UI must scale to any resolution.
- **Volume:** digital volume on the Pi (PipeWire). Amplifier gain is set once at install
  (Pi at max, raise gain until just below distortion). No remote turn-on control for now.
- **Android Auto / CarPlay:** not now; native AGL apps only. If wanted later, a wireless
  CarPlay/AA USB adapter (Carlinkit-type) shown by an AGL app is the preferred route.
- **Internet:** phone hotspot for now; built-in LTE modem later (see hardware.md).

## Vehicle

- **Engine modes:** no eco/performance switching; performance stays as tuned.
- **Valet concern:** possible later feature: head unit logs drives (top speed, max RPM, hard
  acceleration) from CAN, read-only; guest/valet keys on the body controller can be restricted.
- **Gauges:** recommendation is the Dakota Digital cluster for primary gauges (instant on,
  sunlight readable, works without the Pi); the Pi shows extra data (trans temp, codes, trip).
- **Security:** vehicle security and starting are handled by the body controller, never by the
  infotainment Pi. The Pi is listen-only on the powertrain bus.

## Fascia

- Printer: Bambu Lab P1S (enclosed, 256 mm cube build volume).
- Fit-check prototypes in PLA/PETG; final parts in **ASA** (PLA/PETG soften in a hot car).
  PA-CF only for stiff brackets, and only with a hardened steel nozzle and dry filament.
- Split the fascia into sections that fit 256 mm, with pins/dovetails at seams; weld ASA with
  acetone; brass heat-set inserts for all screws; a metal bracket carries the screen.
- Leave ventilation for the Pi stack (CAN HAT over the Active Cooler).
- Finish: sand, filler primer, SEM trim paint (or wrap) to match the interior.
