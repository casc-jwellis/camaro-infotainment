# Engine wiring (2012 L99 + 6L80 into the '67)

Status: **plan**, nothing cut yet. Built from the donor engine harness and E38 ECM; the donor
BCM and underhood fuse box are not used. Pin data is from lt1swap.com's 2010 Camaro L99 pages
(see Sources). The 2012 harness should match, but **check each wire colour and circuit number
against the harness on the bench before cutting**.

Decisions behind this plan:

| Item | Choice |
|---|---|
| ECM | Donor E38, VATS already off. AFM parts are removed from the engine but **probably still on in the ECM**: the tune must turn it off |
| Harness | Rework the donor engine harness (no bought standalone harness) |
| Fuse box | **Not** the donor underhood box. New compact engine relay/fuse box + separate body fuse panel |
| Fuel pump | **Holley 12-300** in-tank module (255 LPH, 58 psi regulator built in) in an OEM-style '67 tank. Fixed speed on a relay, no Camaro fuel pump controller. See **Fuel system** |
| A/C | **Vintage Air** kit (likely). Its controls and pressure switch run the compressor |
| Tap-shift | **Kept** |
| Emissions | Rear O2s and EVAP removed (tune turns them off). Front O2s kept |

Build order: engine first, on a temporary start panel, before any body wiring. Steps in
**`engine-first-start.md`**.

## The donor harnesses

| Harness | Keep? |
|---|---|
| Engine harness (ECM X1/X2 to engine and transmission) | **Keep**, trimmed as below |
| Forward lamp harness (with the underhood fuse box) | Remove. Keep the fuse box only as a source of relays, terminals and colours |
| Instrument panel / body harnesses | Remove, except the **gas pedal**, **OBD port** and **brake switch** connectors and pigtails |
| Rear harness (fuel pump module, fuel pump controller, EVAP vent) | Remove |

The engine harness meets the rest of the car at two plugs, which become the edges of the new
wiring:

- **X102**: engine harness to forward lamp harness (40 pins). Carries the pedal, brake switch,
  check engine light, fuel pump relay drive, fuel tank sensors, A/C sensor, CAN bus and battery
  feed. Cut it off and land the wires you keep on the new connections below.
- **X3 (X50A)**: engine harness into the bottom of the underhood fuse box (50 pins, about 15
  used). Replaced by the new relay box.

## ECM X1 (black, 73 pins): keep, cut, add

Only used pins are listed.

| Pin | Wire | Circuit | Function | Action |
|---|---|---|---|---|
| 1 | 0.5 OG/BK | 1786 | Park/Neutral signal | **Keep**. From the 6L80 range switch |
| 8 | 0.35 L-GN | 5007 | Backup lamp switch (manual only) | Not used on the automatic |
| 9 | 0.5 L-BU/WH | 6311 | Brake pedal switch | **Keep**. 12 V when pedal **released**, open when pressed |
| 10, 11, 49, 69 | | 1668–1671 | Rear O2 sensor signals | **Cut** |
| 12 | 0.5 OG/BK | 380 | A/C pressure sensor signal | Unused with A/C option A. Leave long and labelled for option B (see **A/C**) |
| 13 | 0.5 TN | 5514 | A/C pressure sensor low ref | Unused with A/C option A. Leave long and labelled for option B (see **A/C**) |
| 16, 70 | 0.5 D-BU / L-BU | 1936, 1937 | Fuel level sensors | **Cut** (the '67 sender goes to the gauges, not the ECM) |
| 17 | 0.5 D-BU | 473 | High-speed fan relay control | **Keep** |
| 18 | 0.35 D-BU | 5985 | Serial data wake-up (key-on 12 V) | **Keep**. Feed from key-on; the 6L80 may need it |
| 19 | 0.5 PK | 439 | Ignition voltage | **Keep**. From the new key-on relay, 15 A |
| 20 | 0.8 RD/WH | 440 | Battery, constant | **Keep**. Constant 12 V, fused |
| 21, 22, 53 | | 6030–6032 | Brake booster vacuum sensor | **Cut** (unless the '67 keeps a vacuum booster and you want it; tune it off) |
| 23, 29, 30, 32, 36, 56 | | 1161, 1162, 1164, 1271, 1272, 1274 | Gas pedal (6 wires) | **Keep**. To the donor pedal |
| 24, 31, 33 | | 890, 6281, 2709 | Fuel tank pressure sensor (EVAP) | **Cut** |
| 26, 42, 54 | | 6109–6111 | Clutch pedal (manual only) | Not used |
| 27 | 0.5 TN | 2501 | High-speed CAN − | **Keep**. To 6L80, OBD port, Pi, gauges |
| 28 | 0.5 TN/BK | 2500 | High-speed CAN + | **Keep**. Same |
| 34 | 0.5 GY | 2700 | A/C pressure sensor 5 V | Unused with A/C option A. Leave long and labelled for option B (see **A/C**) |
| 37, 38, 41 | | 6289, 2760, 492 | IAT, MAF | **Keep** |
| 47 | 0.8 PK/BK | 5290 | Ignition voltage (from powertrain relay) | **Keep** |
| 48 | | | Empty | **Add** a terminal for a tach output if the gauges need a wire (tune turns it on). Not needed if the gauges read CAN |
| 50 | 0.5 D-GN/WH | 465 | Fuel pump relay control | **Keep**. To the new fuel pump relay (12 V drive) |
| 52 | 0.5 PU/WH | 6386 | Starter relay control | See **Starting** |
| 58 | 0.5 D-GN | 335 | Low-speed fan relay control | **Keep** |
| 59 | 0.5 YE | 5991 | Powertrain relay control | **Keep**. Grounds the new powertrain relay coil |
| 61 | 0.5 WH | 1310 | EVAP vent solenoid | **Cut** |
| 63 | 0.5 D-GN/WH | 459 | A/C compressor clutch relay control | Unused with A/C option A. Leave long and labelled for option B (see **A/C**) |
| 64, 65 | | 3223, 3122 | Rear O2 heaters | **Cut** |
| 66, 71, 72 | | | Manual trans only | Not used |
| 68 | 0.5 BN/WH | 419 | Check engine light | **Keep**. To a dash light or the gauges |
| 73 | 2 BK/WH | 451 | Ground | **Keep** |

## ECM X2 (gray, 80 pins)

Almost all of X2 is the engine itself (injectors, coils, crank, cam, knock, throttle body, MAP,
coolant temp, oil pressure, alternator, cam phaser, front O2s). **Keep it all**, except:

| Pin | Circuit | Function | Action |
|---|---|---|---|
| 8 | 428 | EVAP purge solenoid | **Cut** (tune off) |
| 9, 10, 11, 14 | 5491–5494 | AFM lifter solenoids (cyl 1, 4, 6, 7) | **Cut**, with the whole valley-plate connector: the delete kit's valley cover has no solenoids. Turn AFM off in the tune, or the ECM sets open-circuit codes for these solenoids |
| 33 | 1174 | Oil level switch | Optional. Keep if the oil pan has the sensor |

## New engine relay and fuse box

Replaces the donor underhood fuse box. Full design in **`relay-box.md`**: a sealed Bussmann RTMR
module with the powertrain, key-on, fuel pump, starter and (spare) A/C relays and their fuses,
plus separate fan relays. It follows the factory split and fuse sizes.

Rules from the factory design and the swap guides:

- Key-on power to the ECM, transmission, injectors and coils must **stay on while cranking**.
- The ECM and the 6L80 should not drop power at different times. A forum report blamed CAN
  errors on both being switched by one relay in a bad order; keep the factory split (key-on
  relay and powertrain relay) and they come up the way GM designed.
- Good grounds: engine block to battery negative, engine to body, ECM ground (X1-73) to the
  engine.

## Starting

The E38 in this car **drives the starter relay itself** (X1-52) when the BCM asks over CAN.
There is no crank request wire. Without the BCM, choose one:

1. **Tune change** (preferred if the tuner can do it): the ECM cranks on its own request, and
   still blocks cranking when the engine is running. Ask the tuner.
2. **Direct wiring**: body controller start output → Park/Neutral switch → brake switch →
   starter relay coil. X1-52 is left unused. There's no key: see `body-power.md` → Power modes.

## A/C (Vintage Air)

A Vintage Air kit has its own controls and a binary (or trinary) pressure switch, and switches
the compressor clutch itself. The donor A/C lines and their GM pressure sensor are replaced.

The E38 normally learns the A/C is on from the factory climate control over CAN (there is **no
request wire**), and uses that to raise the idle, cut the compressor at full throttle and run
the fans. With Vintage Air there are two ways to wire it:

| Option | How | Notes |
|---|---|---|
| **A. Vintage Air on its own** (simplest) | Vintage Air's compressor output → its pressure switch → clutch, as in its instructions. ECM X1-12, 13, 34 and 63 unused | The ECM doesn't know the A/C is on. The tune raises idle airflow a little so the idle doesn't sag when the compressor kicks in. Fans with A/C: a trinary switch, or Vintage Air's compressor output, grounds the fan relay through a diode (the lt1swap fan page shows this splice) |
| **B. ECM in the loop** | Vintage Air's compressor output → a CAN A/C request module (e.g. RPM Extreme) → ECM. The ECM drives the clutch relay (X1-63); Vintage Air's pressure switch stays in series with the clutch | ECM raises idle, cuts the compressor at full throttle and high coolant temperature, and runs the fans. Costs the module, and the ECM also wants its pressure sensor (X1-12, 13, 34): add a GM pressure sensor port to the high side line |

Start with **A**: it's what Vintage Air documents and it works without the tuner. B can be added
later without rewiring the engine harness, as long as X1-12, 13, 34 and 63 are left long and
labelled instead of cut out.

## 6L80 and tap-shift

The 6L80's controller is inside the transmission and talks to the ECM over CAN. It needs:

- Constant battery (15 A), key-on (20 A) and ground.
- CAN to the ECM (the same pair as X1-27/28).
- The Park/Neutral signal to ECM X1-1. Backup lights need a reverse switch: in the 2012 car the BCM
  ran them from CAN (see `body-power.md`, Open items).

**Tap-shift** needs two things:

- **Shifter switches:** the shifter's manual mode, up and down switches feed the transmission
  controller as a resistor ladder (Corvette-style values, to be confirmed on the donor shifter).
  Wheel buttons in the 5th gen go through the BCM, so they won't work without it.
- **Transmission and ECM tune:** tap-shift must be enabled, and **no stored trouble codes** in
  the transmission controller, or it refuses manual mode. A swap without the BCM, ABS and
  cluster sets lost-communication codes, so those must be turned off in the tune.

Options for the switches:

| Option | Notes |
|---|---|
| Donor shifter (if it fits the '67 console) | Factory wiring; check the resistor values on the bench |
| Aftermarket 6L80 shifter with +/− (e.g. Lokar, Speartech) | Speartech supplies a standalone tap up/down feed; their instructions say the ECM and transmission tune must be changed for tap-shift |
| Wheel or console buttons | Wire them in place of the shifter's switches with the same resistor values. (The Classic Instruments tap-shift module is for the later 10-speed, not the 6L80) |

## Fuel system

| Part | Choice | Notes |
|---|---|---|
| Pump module | **Holley 12-300** (OE-style EFI module for 1967–69 Camaro/Firebird) | Drops into the factory-style tank in place of the original sender and pickup. 255 LPH pump, **58 psi regulator inside the module**, fuel level sender for the factory gauge. Rated to about 550 hp: enough for this engine |
| Regulator | None extra | Already in the module. **Don't** add a C5 Corvette filter-regulator too |
| Filter | Inline EFI filter (10 micron) after the tank | Any quality EFI filter with the right fittings |
| Line | One feed line to the engine, 3/8 in hard line or -6 AN | No return line to the engine (the L99 rail is returnless). LS rail quick-connect adapter at the engine |
| Tank | OEM-style '67 tank | Check the module's instructions for any changes to a stock tank. A stock tank has no baffle, so low fuel and hard corners can uncover the pickup; keep it above about a quarter tank on spirited drives, or use an EFI tank (Holley 19-100/19-101 complete tank kits for 1967–68 include the pump) |

Wiring: ECM X1-50 drives the engine box's fuel pump relay (R3) → F8 → pump. A 255 LPH pump at
58 psi typically draws 10–15 A: F8 at 20 A, 12 AWG to the tank, good ground at the tank.
Sender to the gauges (check the sender's ohm range against the gauges).

The tune runs the pump at fixed speed and fixed 58 psi (see the checklist below).

## Tune checklist (for the tuner)

- **First, read the ECM and save a copy of the tune that's on it now** (E38, hardware 12639269,
  broadcast code AAR2). It shows what the seller's tune already changed, and is the way back if
  anything goes wrong.

- VATS off (done).
- **AFM off** (engine parts are removed, the ECM probably still has it on). Turn off its trouble codes too.
- **Cam: Texas Speed 25-TSPL99VVT-1.2** (223°/233°, .629"/.629", 114° LSA). Needs a full custom
  tune, not a stock file with VATS and AFM off: idle airflow and speed, fuel (MAF and VE),
  spark, and the cam phaser (VVT) tables. Texas Speed's L99 VVT cams need a phaser limiter, so
  the tune must not command more cam phasing than the limiter allows. Installed: **COMP Cams
  5456** limiter (about 22° per retailers; confirm with COMP). Full parts list in `vehicle.md`.
- **Cam phaser table from Texas Speed:** `tune/tsp-vvt-1.2-intake-cam-position.txt` (copied from
  HP Tuners, "Intake Cam Position - Low Baro", 33×33). Every row is the same: 0° across the
  first 18 columns, then rising to 7.1° and 6.6° in the last column, so the cam sits at its
  ground position (107° intake centreline) most of the time and advances up to about 7° in
  one end of the range. The axis labels weren't copied; check which axis the columns are
  (likely rpm). Well inside the limiter's range. **The same values go in both the Low Baro and
  High Baro tables** (near sea level the ECM uses mostly High Baro).
- Rear O2s off, EVAP off, brake booster vacuum sensor off.
- Fuel pump: fixed-speed relay control (no fuel pump controller), fixed 58 psi fuel pressure.
- Lost-communication codes off for BCM, cluster, ABS, airbag, climate control, fuel pump
  controller.
- Cranking without the BCM (if option 1 under Starting).
- A/C: option A, raise idle airflow when the compressor runs (or option B: A/C request module).
- Tap-shift enabled; transmission codes for the missing modules off.
- Tire size and axle ratio for the '67 (speed on CAN and any speed output).
- Tach output on X1-48 if needed.
- Fans: on temperatures to suit the '67's radiator.

## Open items

- [ ] For the tuner: the engine build list in `vehicle.md`, and what tune is on the ECM now (seller says VATS is off).
- [ ] Confirm the 2012 harness matches these 2010 pin lists (colours and circuit numbers).
- [x] Relay box: Bussmann RTMR build, see `relay-box.md` (its own open items list the rest).
- [ ] Ask the tuner: cranking without the BCM, idle with A/C, tap-shift support.
- [ ] Confirm the Vintage Air kit; A/C option A or B.
- [ ] Choose the shifter; measure its tap-shift resistor values.
- [ ] Order the Holley 12-300 module, filter, line and fittings; check fit in the OEM-style tank.

## Sources

- [lt1swap.com: 2010 Camaro L99/LS3](https://lt1swap.com/2010camaro.htm)
- [lt1swap.com: ECM X1/X2 pinouts](https://lt1swap.com/2010camaro_ecm_pinouts.htm)
- [lt1swap.com: underhood fuse block X3](https://lt1swap.com/2010camaro_underhood_x3.htm)
- [lt1swap.com: X102 engine to forward lamp harness](https://lt1swap.com/2010camaro_x102.htm)
- [lt1swap.com: general harness notes (brake switch, fans, fuel pump)](https://lt1swap.com/wiringharness.htm)
- [PSI 2010–14 L99/6L80 standalone harness](https://www.psiconversion.com/hotrod/HAR-1079.html)
- [ls1tech: E38 A/C wiring](https://ls1tech.com/forums/conversions-swaps/1793907-08-e38-ac-wiring.html)
- [ls1tech: RPM Extreme A/C request module](https://ls1tech.com/forums/conversions-swaps/1931123-rpm-extreme-ac-request-module.html)
- [67-72 Chevy Trucks: E38 A/C pressure sensor without BCM](https://www.67-72chevytrucks.com/vboard/showthread.php?p=8466406)
- [HP Tuners: 6L80 tap-shift thread](https://forum.hptuners.com/showthread.php?p=364258)
- [Speartech 6L80 harness instructions (tap up/down)](https://classicinstruments.com/userfiles/files/Manuals/Speartech%20Parts/TSSB0317%20Instructions.pdf)
- [Classic Instruments tap-shift switch module](https://shop.classicinstruments.com/tap-shift-switch-module)
- [ls1tech: 6L80 tap up/down shifting](https://ls1tech.com/forums/generation-iv-external-engine/1765411-6l80-tap-up-down-shifting.html)
- [HP Academy: fuel pump controller bypass](https://www.hpacademy.com/forum/build-threads/show/ls3-fpcm-bypass)
