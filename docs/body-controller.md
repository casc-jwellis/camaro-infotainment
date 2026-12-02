# Body controller (custom ESP32 BCM)

Status: **design draft**, nothing built yet. The 2012 Camaro BCM is not used.

## Goals

| Phase | Features |
|---|---|
| 1. Body | Power windows (front + rear quarters, optional), power locks, trunk release, interior/courtesy lights with fade, accessory power, status to the head unit |
| 2. Keyless entry | Phone and key fob unlock/lock over BLE with cryptographic challenge-response; walk-away lock; optional UWB ranging against relay attacks |
| 3. Keyless start | Push-button start with hardware interlocks (see Safety). May instead signal an aftermarket start system |

## Architecture

```
            Body CAN (private, CAN HAT channel 2)
 Pi 5 head unit ◄──────────────────────────────► ESP32-S3 body controller
 (status, settings,                                ├─ window motors (H-bridges, current sense)
  door/window screen)                              ├─ lock actuators (H-bridges)
                                                   ├─ trunk release, courtesy lights (high-side switches)
 GMLAN powertrain bus (ECM, 6L80) ── not connected  ├─ switch inputs (door, window, lock, ajar, trunk)
                                                   └─ BLE (phone/fob), optional UWB module
```

- **One central controller** under the dash; motors and switches wired through the door boots.
  (Per-door modules on CAN are possible later but add complexity.)
- **ESP32-S3**: BLE 5, built-in CAN controller (TWAI), secure boot v2 and flash encryption.
  Same chip family as the T-Encoder-Pro knob, so one toolchain.
- The body controller **works on its own**. The Pi only shows status and changes settings;
  if the Pi is off or broken, windows, locks and entry still work.
- Not connected to the powertrain bus. Vehicle speed (for auto-lock) comes from the Pi over the
  body bus; that feature simply turns off if the Pi is not running.

## I/O list (draft)

| Function | Qty | Driver / input | Notes |
|---|---|---|---|
| Window motors | 2 (4 with rear quarters) | Full H-bridge, current sense (e.g. VNH7070-class) | Stall detection for auto-up/down; **anti-pinch** on auto-up |
| Lock actuators | 2 (+ trunk if motorized) | H-bridge or half-bridges | Short pulses; actuator current ~5–10 A peak |
| Trunk release | 1 | Smart high-side switch | Pulse |
| Courtesy / puddle lights | 2–4 | Smart high-side switch, PWM | Fade in/out |
| Accessory power out | 1 | High-side switch or relay | Retained accessory power after key-off |
| Window switches | 4–6 | Digital in, debounced, protected | Driver master + passenger |
| Lock switches | 2 | Digital in | |
| Door ajar / lock status | 2–4 | Digital in | |
| Trunk ajar | 1 | Digital in | |
| Ignition / run sense | 1 | Protected input | |
| Reverse / Park-Neutral sense | 1–2 | Protected input | Needed for phase 3 interlock |

## Electrical

- Automotive input stage: reverse-polarity protection, TVS for load dump and spikes, wide-range
  regulator that rides through cranking dips.
- Smart high-side switches / H-bridges with built-in current limit and thermal shutdown;
  fuse each motor circuit.
- CAN transceiver with ESD protection; termination selectable.
- Sealed automotive connectors; conformal-coated PCB.
- **Parked current**: target < 5 mA average (ESP32 light sleep with periodic BLE scan/advertise)
  so the battery lasts weeks of parking.

## Security (phases 2–3)

- Each phone/fob is paired once and holds a private key; the controller stores the public keys.
- Unlock = controller sends a random challenge, phone/fob signs it, controller verifies.
  Never unlock on "known device nearby" (MAC address or signal strength) alone; that is trivially spoofed.
- Relay attacks: require an explicit action (touch handle button / phone app) or add UWB ranging.
- Secure boot + flash encryption enabled; debug/JTAG disabled in the car build.
- VATS is disabled in the ECM, so this controller is the car's anti-theft. Treat it that way.

## Safety (phase 3)

- Starter only cranks in **Park/Neutral with brake pressed**, enforced in hardware wiring
  (not only firmware).
- Once the engine is running, the run/ignition circuit is **held by hardware**; a firmware crash,
  reset or brownout must never cut ignition while driving. Shutting off requires a deliberate,
  valid request (vehicle stopped).
- Hardware watchdog; defined safe states for every output on reset.
- Hidden mechanical override so a dead controller can't strand the car.
- Anti-pinch on any auto-up window.

## Open questions

- Rear quarter windows powered or not?
- Window and lock kits (motors/actuators) — choose kits, then size drivers to their currents.
- Fob: off-the-shelf BLE fob with secure pairing, or custom ESP32-based fob?
- UWB in phase 2, or later?
