# Body and electronics power

Status: **plan**. Covers everything that isn't the engine (that's `relay-box.md`): the car's
basic wiring, the head unit and audio, and the body controller (windows, locks, lights).

## Three parts

| Part | Covers | Where |
|---|---|---|
| **1. Chassis harness** (aftermarket kit for the '67) | Headlights, park/tail, brake, turn signals and hazards, horn, wipers and washer, gauges, backup lights, ignition switch, alternator/charging, blower feed | Its own fuse panel under the dash |
| **2. Electronics fuse block** (new) | Head unit (Pi), display, amplifier, USB charging, body controller | Under the dash, near the head unit and body controller |
| **3. Body controller outputs** | Windows, locks, trunk release, courtesy lights, retained accessory power | Fused per output at the controller (see `body-controller.md`) |

The body controller does **not** run the exterior lights, horn or wipers. Those stay on plain
switches through the chassis harness, so the car is legal and drivable with the controller dead.

### 1. Chassis harness

A complete kit is less work and more reliable than rewiring the '67 by hand, and leaves the
custom work for the parts that are actually custom:

| Kit | Notes |
|---|---|
| American Autowire Classic Update, 1967–68 Camaro (**500661**) | 18 circuits, front-mount fuse block. Owners mention spare battery and ignition circuits and an electric fan / fuel pump circuit |
| Painless 24-circuit Classic-Plus, 1967–68 Camaro/Firebird (**20101**) | 24 circuits, factory-style fit and colours. 1967 RS cars also need the 30818 headlight harness |

Either one: skip its engine/EFI circuits (the engine has its own box), and use one of its
ignition circuits as the **key-on signal** for the engine box's key-on relay.

### 2. Electronics fuse block

A blade fuse block with a ground bus (Blue Sea Systems ST-style, 12 circuits), fed from the
battery through **one 60 A fuse or breaker at the battery**, 6–8 AWG. Low-current switched feeds
come from the chassis harness's key switch.

| Fuse | Rating | Feed | Goes to |
|---|---|---|---|
| E1 | 10 A | Battery, constant | Pi power controller (12 V in) → 5 V buck → Pi 5, CAN HAT, USB (knob, camera, GPS, sound card) |
| E2 | 2 A | Accessory (key ACC/RUN) | Pi power controller **sense** input ("key off → shut down") |
| E3 | 5 A | Pi power controller switched 12 V | Display (if it needs its own 12 V) |
| E4 | 2 A | Pi power controller switched 12 V | Amplifier **remote turn-on**, so the amp turns off after the Pi shuts down |
| E5 | 5 A | Battery, constant | Body controller logic (always on, BLE/UWB/NFC; parked target < 5 mA) |
| E6 | 2 A | Ignition (RUN) | Body controller ignition sense |
| E7 | 10 A | Accessory | USB-C phone charging |
| E8–E12 | | | Spare |

**Separate heavy feeds** (fused at the battery, not through the block):

| Feed | Fuse | Wire | Notes |
|---|---|---|---|
| Amplifier power | Per the amp's manual (typically 30–40 A for a compact 4-channel) | Per the manual (usually 8 AWG) | Fuse within 18 in of the battery. Amp ground to the same point as the Pi |
| Body controller motor power | 40 A | 8 AWG | Feeds the window and lock H-bridges, each fused to its motor's measured stall current |
| Vintage Air blower and controls | Per Vintage Air's instructions | | Usually its own fused battery feed and an ignition-switched relay |

### 3. Body controller outputs

Already planned in `body-controller.md`: 4 window motors, 2 lock actuators, trunk release,
courtesy/puddle lights with fade, and retained accessory power (windows still work for a while
after key-off). Each output has its own fuse or current-limited driver; fuse sizes wait for the
motor current measurements.

## Grounds

- Battery negative to engine block (4 AWG or larger) and to body.
- **One ground point under the dash** for the Pi, display, amplifier and sound card (and the
  body controller logic). Shared ground avoids alternator whine.
- Motor grounds (windows, locks) go back by their own wires, not through the audio ground point.

## Parked battery drain

| Item | Parked draw |
|---|---|
| Body controller | < 5 mA target |
| Pi power controller | Off after shutdown (check its standby draw) |
| Amplifier | Off (remote turn-on low) |
| Dakota Digital cluster, clock | Per their manuals |

A **battery disconnect** for long storage is still worth fitting.

## Open items

- [ ] Choose the chassis harness kit (American Autowire 500661 or Painless 20101).
- [ ] Choose the amplifier (sets its fuse and wire size).
- [ ] Choose the Pi power controller (ignition-sense shutdown, switched 12 V outputs).
- [ ] Battery location (front or trunk): sets where the battery fuses go.
- [ ] Window motor currents (sets the body controller's per-motor fuses).

## Sources

- [Summit: American Autowire Classic Update 1967–68 Camaro, 500661](https://www.summitracing.com/parts/aww-500661)
- [JEGS: Painless 24-circuit Classic-Plus 1967–68 Camaro/Firebird, 20101](https://jegs.com/i/Painless-Performance-Products/764/20101/10002/-1)
- [Pro-Touring: chassis harness discussion](https://www.pro-touring.com/archive/index.php/t-138746.html)
- [StangNet: Painless vs American Autowire](https://stangnet.com/mustang-forums/threads/painless-vs-american-autowire-chassis-wiring-harnesses.828547/?amp=1)
