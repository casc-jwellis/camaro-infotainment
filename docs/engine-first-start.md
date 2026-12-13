# Engine first: harness, engine box and a temporary start panel

Status: **plan**. Goal: get the engine, transmission and fuel system running **before** any
body or interior wiring. Uses only the engine harness (`engine-wiring.md`), the engine box
(`relay-box.md`) and a small **temporary start panel**. No body controller, no under-dash box,
no Pi.

The temporary panel is wired the way the final **hidden override** will be (`body-power.md` →
Power modes), so it isn't throwaway: it later moves under the dash and gets hidden.

## 1. Before anything is cut

- [ ] **Read the ECM with HP Tuners and save the current tune** (and the 6L80 transmission
      controller's). This is the way back.
- [ ] Photograph the harness, every connector and its routing on the donor layout.
- [ ] Get the 2012 factory wiring diagrams (engine controls, starting, fuse box). The lt1swap
      pin lists are for a 2010; check colours and circuit numbers against the bench harness.
- [ ] Tuner: a **base tune to start and idle** (VATS off, AFM off, rear O2/EVAP off, missing
      module codes off, fixed-speed fuel pump, cam phaser table, idle airflow for the cam).
      The full tune comes later from datalogs.

## 2. Harness on the bench

- [ ] Unwrap only as far as needed (lt1swap's advice), following the keep/cut tables in
      `engine-wiring.md`.
- [ ] Remove: rear O2s, EVAP purge and vent, fuel tank sensors, brake booster vacuum sensor,
      AFM valley-plate branch. **Leave the A/C wires** (X1-12, 13, 34, 63) long and labelled.
- [ ] Cut off X102 (to the body) and X3 (to the old fuse box). Land each kept wire on its new
      destination: engine box, OBD port, pedal, temporary panel. Label both ends.
- [ ] Build the engine box (RTMR 15303-4-0-4): relays R1–R4 (R5 spare), fuses F1–F9, and the
      constant fuses F11–F13. Fan low and high relays, sized to the fans.
- [ ] Re-wrap, loom and seal connectors.

## 2b. 6L80 reseal (it sat for years)

While the transmission is out of the car is the only easy time for the front seal.

| Seal | Replace? | Notes |
|---|---|---|
| Front (torque converter) seal | **Yes** | Cheap; only reachable with the transmission out. GM's own fix for a front leak also replaces the converter's fluid seal |
| Output (tailshaft) seal | **Yes** | The '67 driveshaft yoke rides on it. GM bulletins for output-area leaks sometimes call for the whole extension housing: check where it's wet first |
| Pan gasket + filter | **Yes** | Remove the old filter's neck seal from the case if it stays behind; one seal only |
| Electrical connector sleeve (pass-through) | **Yes** | Its O-rings are a common 6L80 leak; cheap while the pan is off |
| Cooler line fittings | **Yes** | New lines or adapters for the '67 radiator anyway |
| Fill/check plug | **Yes** | New O-ring/washer |
| Manual shift shaft seal | Only if wet | |
| Front pump / stator support gasket, internal seals | No, unless it leaks or shifts badly | Internal seals usually swell back once fluid circulates. Fresh fluid first |

- **Fluid:** drain what's in it; fill with fresh **Dexron VI**. No dipstick: final level at the
  check plug, engine idling, fluid at GM's check temperature (HP Tuners shows the transmission
  temperature).
- **Torque converter:** make sure it's fully seated (it drops in three steps) before bolting the
  transmission to the engine.
- **After the first drives:** the transmission's learned shift settings will relearn; the tuner
  may reset them.

## 3. Temporary start panel

A small box on a fly lead into the cab (or on the fender for bench runs).

| Part | Wiring | Notes |
|---|---|---|
| Main fuse | Battery → 5 A fuse → panel | Feeds everything below |
| **IGN toggle** (lit) | → engine box **R2 coil** | R2 then powers ECM ignition, wake-up, 6L80 and MAF |
| **START button** (momentary) | → interlock (below) → engine box **R4 coil** | Only works with IGN on (feed it from the IGN toggle) |
| **Check engine light** (LED + resistor, or a 12 V lamp) | IGN → lamp → **ECM X1-68** | ECM grounds it. Bulb check at key-on |
| **Brake switch** | IGN → donor brake switch (normally closed) → **ECM X1-9** | ECM wants 12 V with the pedal **released**. If the pedal isn't in yet, a toggle that's on = released |
| **Gas pedal** | Donor pedal, 6 wires to X1-23, 29, 30, 32, 36, 56 | Mount it temporarily where it can be reached safely |
| **OBD-II port** | Pin 16 battery (fused 10 A), 4 and 5 ground, 6 CAN high (X1-28 pair), 14 CAN low (X1-27 pair) | For HP Tuners. Donor port and pigtail if it survived |
| **Mechanical oil pressure gauge** | Temporary, at the sender port with a tee | First start after a cam swap: trust a real gauge, not the sensor |

**Start interlock.** The final design puts **Park/Neutral and brake** in series before R4. Open
question: where a hardware Park/Neutral contact comes from on this 6L80 (its range switch is
inside the transmission and read by its controller). Check on the bench:

- whether **ECM X1-1** (Park/Neutral signal, automatic-only circuit) is driven by the
  transmission controller. If it is, a small relay on it is the hardware interlock;
- or use the Park/Neutral switch on the shifter (most aftermarket 6L80 shifters have one);
- or let the ECM crank through X1-52 (tune option 1 in `engine-wiring.md`), which uses the
  transmission's range over CAN.

Until that's settled: **brake switch in series** with the START button, the transmission in
**Park**, wheels chocked, and nobody near the front of the car.

## 4. Power-up checks (engine not cranking)

Battery on a charger. With IGN on:

- [ ] ECM powers up: HP Tuners connects through the OBD port, reads VIN/OS, no ECM errors.
- [ ] Transmission controller answers on CAN (HP Tuners sees it).
- [ ] R1 (powertrain) clicks on; 12 V at F1–F4. R2 gives 12 V at F5–F7.
- [ ] **Fuel pump primes ~2 s** (R3). Check for leaks with the system pressurised; pressure at
      the rail ~58 psi.
- [ ] Check engine light comes on.
- [ ] HP Tuners output controls: fans low/high, fuel pump.
- [ ] Sensor readings sane: coolant and air temp ≈ ambient, MAP ≈ barometric, throttle position
      follows the pedal (throttle body moves), oil pressure 0.
- [ ] Clear the codes and note which ones come back (missing modules should be off in the tune).

## 5. Before the first start

- [ ] Oil filled. **Prime the oil system**: pull the fuel pump fuse (F8) and the injector fuses
      (F1, F2), crank in short bursts until the gauge shows pressure.
- [ ] Coolant filled and bled (open the LS steam vents/bleed until it runs clear).
- [ ] 6L80 filled (final level check is hot, engine running, per GM's procedure).
- [ ] Exhaust connected, fan(s) working, fire extinguisher at hand.
- [ ] Laptop logging in HP Tuners for the first start.

## 6. First start and running

- [ ] Fuses back in. IGN on, wait for the fuel prime, brake on, START.
- [ ] Watch oil pressure first. Idle; check leaks, charging voltage (alternator), coolant
      temperature, fans switching on, check engine codes.
- [ ] Bring it to temperature; check the transmission level hot.
- [ ] Send datalogs to the tuner; refine the tune.

## Parts for this stage

- RTMR 15303-4-0-4 (ordered), micro relays (35 A, suppressed coils for R1, R3, R5), mini fuses,
  RTMR terminals and cavity plugs, terminal crimper.
- Small sealed fuse holder (F11–F13), 60 A main fuse/breaker at the battery.
- Fan relays and fuses (once the fans are chosen).
- Temporary panel: lit toggle, momentary button, fuse holder, CEL lamp, project box.
- OBD-II port (donor or new) and HP Tuners interface with credits for the E38 and the 6L80.
- Mechanical oil pressure gauge and tee.
- Wire (10–20 AWG per `relay-box.md`), heat-shrink, loom, labels.
- Fuel system: Holley 12-300 module (58 psi regulator built in), inline EFI filter, 3/8 in or
  -6 AN feed line, LS rail adapter (see `engine-wiring.md` → Fuel system).
