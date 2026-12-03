# Body controller (custom ESP32 BCM)

Status: **design draft**, nothing built yet. The 2012 Camaro BCM is not used.

## Goals

| Phase | Features |
|---|---|
| 1. Body | Power windows (front + rear quarters), power locks, trunk release, interior/courtesy lights with fade, accessory power, status to the head unit |
| 2. Keyless entry | Phone and key fob unlock/lock: BLE for secure challenge-response + **UWB ranging** (in the initial build) to block relay attacks; walk-away lock |
| 3. Keyless start | Push-button start with hardware interlocks (see Safety). May instead signal an aftermarket start system |

## Architecture

```
            Body CAN (private, CAN HAT channel 2)
 Pi 5 head unit ◄──────────────────────────────► ESP32-S3 body controller
 (status, settings,                                ├─ window motors (H-bridges, current sense)
  door/window screen)                              ├─ lock actuators (H-bridges)
                                                   ├─ trunk release, courtesy lights (high-side switches)
 GMLAN powertrain bus (ECM, 6L80) ── not connected  ├─ switch inputs (door, window, lock, ajar, trunk)
                                                   ├─ BLE (phone/fob)
                                                   └─ UWB module (DW3000-class) for distance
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
| Window motors | 4 (2 front doors, 2 rear quarters) | Full H-bridge per motor, current sense (VNH7070-class or better; size to measured stall current) | Electric-Life 2-wire reversible DC motors, no position sensor: stall detection for end of travel, ripple counting for position; **anti-pinch** on auto-up |
| Lock actuators | 2 (+ trunk if motorized) | H-bridge or half-bridges | Short pulses; actuator current ~5–10 A peak |
| Trunk release | 1 | Smart high-side switch | Pulse |
| Courtesy / puddle lights | 2–4 | Smart high-side switch, PWM | Fade in/out |
| Accessory power out | 1 | High-side switch or relay | Retained accessory power after key-off |
| Window switches | 6 | Digital in, debounced, protected | Driver master (4 windows) + passenger door (2). Switches only signal the controller; no motor current through them |
| Lock switches | 2 | Digital in | |
| Door ajar / lock status | 2–4 | Digital in | |
| Trunk ajar | 1 | Digital in | |
| Ignition / run sense | 1 | Protected input | |
| Reverse / Park-Neutral sense | 1–2 | Protected input | Needed for phase 3 interlock |

## Window kits

| Position | Kit | Contents | Notes |
|---|---|---|---|
| Front doors | Electric-Life **GM86-0067-K** (JEGS 366-GM86-0067-K), 1967 Camaro/Firebird | 2 regulators with motors | Switches, relays and harness **not included** (not needed: the controller drives the motors). One retailer lists it as discontinued; check stock |
| Rear quarters | Electric-Life **GM104-6769-K** (JEGS 366-GM104-6769-K), 1967–69 Camaro/Firebird coupe/convertible | 2 scissor regulators with motors | Switches/harness not included. Needs ≥1 in. glass-to-door gap, 1 7/8 in. door thickness, ≥5 in. below glass when down |

To do when the kits arrive: measure each motor's running and **stall current** at 12–14 V
(bench supply + clamp meter) and the full up/down travel time. These set the H-bridge
rating, fuse sizes and the stall/anti-pinch thresholds.

## UWB keyless entry

- Car side: Qorvo DW3000-class UWB module on the body controller (SPI), antenna placed
  centrally (e.g. under the package tray or headliner) so distance is measured from the cabin.
- Phones: UWB phones range to the car through a companion app. BLE sets up the secure session,
  UWB measures distance.
  - **Primary phone: Google Pixel 9 Pro (has UWB).** Companion Android app (Kotlin) using the
    Jetpack UWB library (`androidx.core.uwb`); session parameters exchanged over BLE.
    Google's built-in Digital Car Key (CCC standard) is only for carmakers, so we use our own app.
  - iPhone (later, optional): Apple's Nearby Interaction accessory protocol.
  - Non-UWB phones: BLE key + door-handle button or NFC tap instead of walk-up unlock.
- Fob: **custom ESP32 + DW3000 fob** (decided) as the backup key; see below.
- Unlock only when the cryptographic check passes **and** UWB distance is within range
  (e.g. < 2 m) — a relayed signal can't fake the time-of-flight.

## Keys and pairing

- The controller holds a **key list** (target: up to 16 keys). Each key = a phone or fob with its
  own key pair; the controller stores only public keys. Every key has a name, role and status.
- **Roles**
  - *Owner*: unlock, lock, start, add/remove keys.
  - *Driver*: unlock, lock, start.
  - *Guest/valet* (optional): unlock/lock, start allowed or not, optional expiry date. The head unit
    can log drives made with this key.
- **Adding a key** requires: an existing owner key present **and** physical presence in the car
  (ignition on, confirm on the head-unit screen or a hidden button). New phones get their key
  through the companion app; fobs pair over BLE in the same mode.
- **Removing a key**: from the head unit screen or the owner's app. "Lost key" removes it at once.
- **First key**: created during installation with a one-time setup code / jumper on the controller.
- Key list lives in the controller's encrypted flash; the head unit only shows and edits it via
  the body bus. Losing the Pi never loses keys.

## Custom fob (backup key)

- ESP32 low-power variant (e.g. ESP32-C6/H2/C3) + DW3000 UWB module + secure element or the
  ESP32's encrypted storage for the private key.
- Buttons: lock, unlock, trunk. Walk-up unlock works like the phone (BLE + UWB).
- Power: ESP32 + UWB is too hungry for a coin cell over months; plan a small rechargeable LiPo with
  USB-C (or a large coin cell with aggressive sleep). Motion sensor wakes UWB only when the fob moves.
- Physical override: the car keeps a non-electronic way in (hidden mechanical lock or override)
  in case the fob and phone are both dead.
- Small 3D-printed or machined case; could be styled after a '67 GM key head.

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

- Lock kit (actuators): undecided; choose, then size drivers to its current.
- Fob battery: rechargeable LiPo vs coin cell.
