# Body and electronics power

Status: **plan**. Everything that isn't the engine (that's `relay-box.md`): lights, horn,
wipers, gauges, A/C controls, the head unit and audio, and the body controller. **Wired by the
owner** (no chassis harness kit).

## Layout

| Part | Covers | Where |
|---|---|---|
| **Engine box** (Bussmann RTMR 15303-4-0-4, ordered) | Engine and transmission only | Engine bay, near the ECM. See `relay-box.md` |
| **Under-dash fuse and relay box** | Lights, horn, wipers, gauges, A/C controls, head unit, audio, body controller logic, key signals | Under the dash, dry; doesn't need to be sealed |
| **Heavy feeds**, fused at the battery | Alternator, engine box, under-dash box, amplifier, body controller motors, Vintage Air blower | Battery |
| **Body controller outputs** | Windows, locks, trunk release, courtesy lights, retained accessory | At the controller (see `body-controller.md`) |

The body controller does **not** run the exterior lights, horn or wipers. Those stay on plain
switches, so the car is legal and drivable with the controller dead.

## Key switch → relays

The '67 key switch only signals; it doesn't carry the load. It drives:

| Relay | Coil from key | Powers |
|---|---|---|
| **ACC** | Accessory (ACC and RUN, off while cranking) | The under-dash box's accessory fuses |
| **IGN** | Run (RUN **and** crank) | The under-dash box's ignition fuses, and the engine box's key-on relay (R2) |
| Start signal | Start | Through the Park/Neutral switch to the engine box's starter relay (R4), unless the tune cranks |

## Under-dash box: circuits

Three fuse groups: **constant** (battery), **accessory** (ACC relay), **ignition** (IGN relay).
Sizes are starting points; check each against the actual bulbs, motors and manuals.

| # | Circuit | Group | Fuse | Notes |
|---|---|---|---|---|
| 1 | Headlights, low beam | Constant | 20 A | Via **headlight low relay**; headlight switch only drives the relay |
| 2 | Headlights, high beam | Constant | 20 A | Via **headlight high relay**, from the dimmer switch |
| 3 | Park, tail, marker, license lights | Constant | 15 A | From the headlight switch |
| 4 | Dash/instrument lighting | Constant | 5 A | Through the dimmer (or to the gauges' dimmer input) |
| 5 | Brake lights | Constant | 15 A | Brake light switch. The ECM's brake input (X1-9) is a separate normally-closed switch |
| 6 | Hazards | Constant | 15 A | Through the hazard flasher. Electronic flasher if the lights are LED |
| 7 | Horn | Constant | 20 A | Via **horn relay**, horn button grounds the coil |
| 8 | Gauges, memory | Constant | 5 A | Dakota Digital (or other) constant feed |
| 9 | Pi power controller | Constant | 10 A | → 5 V buck → Pi 5, CAN HAT, USB devices |
| 10 | Body controller logic | Constant | 5 A | Always on (BLE/UWB/NFC); parked target < 5 mA |
| 11 | Turn signals | Ignition | 15 A | Through the turn flasher and column switch |
| 12 | Backup lights | Ignition | 10 A | Needs a reverse switch (see Open items) |
| 13 | Gauges, ignition | Ignition | 5 A | |
| 14 | Engine box key-on relay coil (R2) | Ignition | 5 A | |
| 15 | Body controller ignition sense | Ignition | 2 A | |
| 16 | Vintage Air controls | Ignition | 5 A | Per Vintage Air's instructions; blower on its own heavy feed |
| 17 | Wipers and washer | Accessory | 20 A | Size to the wiper motor |
| 18 | Pi power controller sense | Accessory | 2 A | "Key off → shut down" |
| 19 | Display | Pi switched 12 V | 5 A | If it needs its own 12 V |
| 20 | Amplifier remote turn-on | Pi switched 12 V | 2 A | Amp turns off after the Pi shuts down |
| 21 | USB-C phone charging | Accessory | 10 A | |
| 22 | Start signal | Key START | 5 A | To the Park/Neutral switch → engine box R4 |
| 23–28 | Spares | 2 per group | | |

**Totals: about 28 fuses** (22 used + 6 spare) and **5 relays** (ACC, IGN, headlight low,
headlight high, horn) plus 2 flashers.

### Box options

| Option | Fits | Notes |
|---|---|---|
| **Two Bussmann RTMR 15303 panels** (same family as the engine box) | 20 fuses + 10 micro relays | Same terminals and crimper as the engine box. 20 fuses is a bit short: put circuits 19–20 on the Pi controller's own outputs and the gauges' feeds on one fuse each, or add a third panel |
| **Blade fuse blocks + separate relays** (e.g. Blue Sea Systems ST blade blocks, one per group) | 12 fuses per block | Cheap and easy to wire. Relays and flashers mount on a panel next to them |
| Generic "12 V relay and fuse box" (many relay + fuse slots) | Varies | Cheapest; quality and terminals vary, check the ratings |

## Heavy feeds (at the battery)

| Feed | Fuse | Wire |
|---|---|---|
| Alternator charge wire | Per alternator output (e.g. 150 A mega/ANL) | Per alternator (usually 4 AWG) |
| Engine box main feed | 60 A | 8 AWG |
| Under-dash box main feed | 60–80 A | 6–8 AWG |
| Amplifier | Per its manual (typically 30–40 A) | Per its manual (usually 8 AWG). Fuse within 18 in of the battery |
| Body controller motor power | 40 A | 8 AWG; each window/lock output fused at the controller to its measured stall current |
| Vintage Air blower | Per Vintage Air | Per Vintage Air |

A **power distribution block** or fused bus bar (e.g. a marine-style fuse block for MIDI/ANL
fuses) at the battery keeps these tidy.

## Grounds

- Battery negative to engine block (4 AWG or larger) and to body.
- **One ground point under the dash** for the Pi, display, amplifier and sound card (and the
  body controller logic). Shared ground avoids alternator whine.
- Motor grounds (windows, locks, wipers, blower) go back by their own wires, not through the
  audio ground point.

## Parked battery drain

| Item | Parked draw |
|---|---|
| Body controller | < 5 mA target |
| Pi power controller | Off after shutdown (check its standby draw) |
| Amplifier | Off (remote turn-on low) |
| Gauges (memory) | Per its manual |

A **battery disconnect** for long storage is still worth fitting.

## Open items

- [ ] Choose the under-dash box (RTMR panels or blade fuse blocks + relays).
- [ ] **Reverse signal** for the backup lights, the camera and the Park/Neutral logic. In the
      2012 car the BCM ran the backup lights from the transmission's CAN messages, so without it
      a reverse switch is needed: on the shifter (most aftermarket shifters have one; check the
      donor shifter) or confirm a reverse output from the 6L80.
- [ ] Headlights: halogen or LED (sets fuses 1–2 and the flasher type).
- [ ] Wiper motor (original '67 or upgraded): sets fuse 17.
- [ ] Gauges: Dakota Digital or other (sets fuses 8 and 13).
- [ ] Choose the amplifier and the Pi power controller.
- [ ] Battery location (front or trunk): sets where the heavy feeds go.
- [ ] Window motor currents (body controller fuses).
