# Body controller (custom ESP32 BCM)

Status: **design draft**, nothing built yet. The 2012 Camaro BCM is not used.

## Goals

| Phase | Features |
|---|---|
| 1. Body | Power windows (front + rear quarters), power locks, trunk release, interior/courtesy lights with fade, accessory power, status to the head unit |
| 2. Keyless entry | Phone unlock/lock (NFC card as backup): BLE for secure challenge-response + **UWB ranging** (in the initial build) to block relay attacks; walk-away lock |
| 3. Keyless start | Push-button start with hardware interlocks (see Safety). **Required: the car has no physical key**, so this must work before the car can drive. Power mode relays and override in `body-power.md` |

## Architecture

```
            Body CAN (private, CAN HAT channel 2)
 Pi 5 head unit ◄──────────────────────────────► ESP32-S3 body controller
 (status, settings,                                ├─ window motors (H-bridges, current sense)
  door/window screen)                              ├─ lock actuators (H-bridges)
                                                   ├─ trunk release, courtesy lights (high-side switches)
 GMLAN powertrain bus (ECM, 6L80) ── not connected  ├─ switch inputs (door, window, lock, ajar, trunk)
                                                   ├─ BLE (phones)
                                                   ├─ UWB module (DW3000-class) for distance
                                                   └─ NFC readers (outside windshield corner, console)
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

Both kits are **on hand**. To do next: measure each motor's running and **stall current** at 12–14 V
(bench supply + clamp meter) and the full up/down travel time. These set the H-bridge
rating, fuse sizes and the stall/anti-pinch thresholds.

## UWB keyless entry

- Car side: Qorvo UWB module (likely DWM3001C as a co-processor over UART), antenna placed
  centrally (e.g. under the package tray or headliner) so distance is measured from the cabin.
- Phones: UWB phones range to the car through a companion app. BLE sets up the secure session,
  UWB measures distance.
  - **Primary phone: Google Pixel 9 Pro (has UWB).** Companion Android app (Kotlin) using the
    Jetpack UWB library (`androidx.core.uwb`); session parameters exchanged over BLE.
    Google's built-in Digital Car Key (CCC standard) is only for carmakers, so we use our own app.
  - iPhone (later, optional): Apple's Nearby Interaction accessory protocol.
  - Non-UWB phones: BLE key + door-handle button or NFC tap instead of walk-up unlock.
- Backup key: **NFC card** (see below). A custom UWB fob is a possible later addition.
- Unlock only when the cryptographic check passes **and** UWB distance is within range
  (e.g. < 2 m) — a relayed signal can't fake the time-of-flight.

## Keys and pairing

- The controller holds a **key list** (target: up to 16 keys). Each key = a phone or NFC card with its
  own key pair; the controller stores only public keys. Every key has a name, role and status.
- **Roles**
  - *Owner*: unlock, lock, start, add/remove keys.
  - *Driver*: unlock, lock, start.
  - *Guest/valet* (optional): unlock/lock, start allowed or not, optional expiry date. The head unit
    can log drives made with this key.
- **Adding a key** requires: an existing owner key present **and** physical presence in the car
  (ignition on, confirm on the head-unit screen or a hidden button). New phones get their key
  through the companion app; new NFC cards are enrolled by tapping them on the inside reader.
- **Removing a key**: from the head unit screen or the owner's app. "Lost key" removes it at once.
- **First key**: created during installation with a one-time setup code / jumper on the controller.
- Key list lives in the controller's encrypted flash; the head unit only shows and edits it via
  the body bus. Losing the Pi never loses keys.

## NFC card (backup key)

Tap-to-unlock card, like a hotel key or Tesla key card. No battery, wallet-sized, a few dollars each.

- **Cards:** NXP **MIFARE DESFire EV3** (or NTAG 424 DNA) with AES mutual authentication; each card
  gets its own key, stored in the controller's key list like a phone. **Never** MIFARE Classic or
  card-UID-only checks: those clone in seconds.
- **Outside reader:** behind the glass at a lower corner of the windshield / A-pillar (the '67 coupe
  has no B-pillar, and steel door skins block NFC). Tap the card on the glass to unlock.
- **Inside reader:** in the console; tap to allow start (phase 3) and for key admin.
- **Reader chip:** NXP PN5180 or CLRC663 class (better range through glass and full DESFire
  support than PN532). Connected to the body controller (SPI/UART, short cable runs).
- Pixel phones can also act as an NFC card (Android host card emulation) — a fallback if UWB
  or BLE misbehaves.
- Trade-offs vs a fob: no hands-free unlock and no remote lock/trunk buttons; must tap.
- Physical override still kept (hidden mechanical lock or override) in case everything fails.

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

- Each phone or NFC card is enrolled once and holds its own secret key; the controller stores the matching public/verification keys.
- Unlock = controller sends a random challenge, phone or card answers with its key, controller verifies.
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
- Hidden override (switch to set IGN + start button through the same interlocks) so a dead
  controller can't strand the car. IGN is a **latching relay** so a reset can't drop it. See
  `body-power.md` → Power modes.
- Anti-pinch on any auto-up window.

## Bench development kit

Stage 1 – controller, body bus, one window. **Ordered:** 2 ESP32-S3 boards (Lonely Binary,
genuine ESP32-S3-WROOM-1U N16R8 module, external antenna included), SN65HVD230 CAN transceivers,
optocoupler input board, rocker switches, 2 BTS7960 (IBT-2) H-bridges, fuse block + fuses,
14 AWG wire. On hand: window kits (front + rear), Klein CL390 AC/DC clamp meter, signal wire,
Wago connectors. Motor power on the bench: a **car battery** (the bench supply is too small for
stall current), fused at the + terminal.

Notes for wiring: IBT-2 logic VCC from the ESP32's **3.3 V** (not 5 V); its R_IS/L_IS current-sense
pins need a divider before the ESP32 (they can reach ~5 V on a fault); optocoupler output side
powered from 3.3 V; common ground between battery −, IBT-2 and ESP32.

**First job when the parts arrive:** with each motor (one front, one rear) on the battery directly,
measure running current up/down, stall current (1–2 s, 30 A fuse), full travel time and battery
voltage. Then start the body controller firmware.

| Item | Why |
|---|---|
| Espressif **ESP32-S3-DevKitC-1** (N16R8), x2 | Main controller prototype; second board as a spare / test node |
| SN65HVD230 3.3 V CAN transceiver breakout, x2 | ESP32 ↔ Pi CAN HAT channel 2 (body bus) |
| High-current H-bridge module (BTS7960 43 A class, or Pololu VNH5019) | Drive one Electric-Life window motor on the bench, with current sense |
| PC817 optocoupler input board (12 V → 3.3 V) | Switch and ignition/reverse inputs at car voltage |
| Bench power supply 0–15 V, ≥10 A, or a car battery + charger | Window motors near stall draw well over 5 A |
| DC clamp meter, inline blade fuse holders, 16–18 AWG wire, Wago/terminal blocks | Measure motor currents; protect the bench setup |
| Momentary rocker switches (window up/down) | Stand-in for door switches |

Stage 2 – keys:

| Item | Why |
|---|---|
| PN5180 NFC reader module | Card reader prototype (better range than PN532) |
| MIFARE DESFire EV3 cards (pack) | Backup keys with AES authentication |
| Qorvo **DWM3001CDK** (x2 recommended) | UWB experiments. Phone ranging with the Pixel needs Qorvo's FiRa UCI firmware and our own Android app; Qorvo's ready-made demo app is iPhone-only. Likely final design: ESP32 main controller + DWM3001C module as a UWB co-processor (UART) |

## Open questions

- Lock kit (actuators): undecided; choose, then size drivers to its current.
