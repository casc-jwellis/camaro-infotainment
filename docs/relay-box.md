# Engine relay and fuse box

Status: **design**, nothing bought yet. Replaces the donor 2012 underhood fuse box for the
engine and transmission only. Body circuits (lights, body controller, Pi, audio) are in
`body-power.md`. Pin numbers refer to `engine-wiring.md`.

## Choice

| Option | Verdict |
|---|---|
| **Build it with a Bussmann RTMR module** (sealed, IP66, rear-terminal, mini fuses + micro relays) | **Chosen.** Made for exactly this, sealed against engine-bay water, and every circuit can be laid out to match the factory split |
| Ready-made LS fuse/relay box (Link, BP Automotive, generic eBay) | Built for simpler swaps: usually only ignition, fuel pump, fan and A/C relays. No powertrain relay driven by the ECM, no separate transmission feeds. Would need rework anyway |
| Donor underhood fuse box | No. Most of it is body circuits driven by the BCM, which isn't used |

The relay box has **no electronics**: it must start and run the engine even if the Pi and the
body controller are dead.

## Layout

Three parts, mounted close to the ECM and battery feed:

1. **Engine box** (Bussmann RTMR **15303-4-0-4**, 5 micro relays + 10 mini fuses, nothing
   bussed, so each fuse can be fed from a different relay). Relays R1–R5 and fuses F1–F10.
2. **Constant-battery fuses** (small sealed fuse holder, 3 ways): F11–F13.
3. **Fan relays** (two 40 A relays and maxi fuses, near the fans or the battery). Sized to the
   fans once chosen.

One main feed from the battery to the engine box: **60 A** fuse or breaker at the battery,
8 AWG.

## Relays

| Relay | Coil + | Coil − | Contacts switch | Feeds |
|---|---|---|---|---|
| **R1 Powertrain** | Battery (via F13) | **ECM X1-59** (ECM grounds it) | Battery → | F1, F2, F3, F4 |
| **R2 Key-on (run)** | Under-dash IGN relay (latching, on in run **and** crank; see `body-power.md`) | Ground | Battery → | F5, F6, F7 |
| **R3 Fuel pump** | **ECM X1-50** (ECM supplies 12 V) | Ground | Battery → | F8 |
| **R4 Starter** | Start signal (see below) | Ground (see below) | Battery → | F9 → starter solenoid |
| **R5 A/C clutch** (spare) | Battery | **ECM X1-63** (ECM grounds it) | Battery → | F10 → compressor clutch. Only used with A/C option B |
| **Fan low** (separate) | Battery | **ECM X1-58** (ground) | Battery → fan fuse | Fan(s), low speed |
| **Fan high** (separate) | Battery | **ECM X1-17** (ground) | Battery → fan fuse | Fan(s), high speed |

Micro relays: 35 A rated (ISO 280 micro). Bought: Song Chuan 301-1C-C-R1-U01 (5-pin, resistor across the coil). Put a diode or resistor-suppressed relay on every
coil the ECM drives (R1, R3, R5, fans), the same as the factory ones; an unsuppressed coil can
damage the ECM's driver.

**R4 Starter**, depending on the choice in `engine-wiring.md` → Starting:

- *Tune change:* the coil is driven by **ECM X1-52**. Check on the bench whether X1-52 supplies
  12 V or grounds the coil before wiring it (the factory diagram for the 2012 fuse box will
  show it).
- *Direct wiring:* body controller start output → Park/Neutral switch → brake switch → coil +,
  coil − to ground. The hidden override start button joins before the Park/Neutral switch.

## Fuses

Factory sizes and names in brackets.

| Fuse | Rating | Fed by | Goes to |
|---|---|---|---|
| F1 | 20 A | R1 | Injectors and coils 1, 3, 5, 7 (F10U) |
| F2 | 20 A | R1 | Injectors and coils 2, 4, 6, 8 (F9U) |
| F3 | 15 A | R1 | ECM X1-47 ignition (F5U) |
| F4 | 10 A | R1 | Front O2 sensor heaters (F7U). Rear O2s removed, so F8U isn't needed |
| F5 | 15 A | R2 | ECM X1-19 ignition and X1-18 wake-up (F20U) |
| F6 | 20 A | R2 | 6L80 ignition (F19U) |
| F7 | 7.5 A | R2 | MAF sensor (F14U) |
| F8 | 20 A | R3 | Fuel pump. Size to the pump once chosen |
| F9 | 30 A | R4 | Starter solenoid |
| F10 | 10 A | R5 | A/C compressor clutch (spare, option B) |
| F11 | 10 A | Battery, constant | ECM X1-20 |
| F12 | 15 A | Battery, constant | 6L80 constant battery (F2U) |
| F13 | 5 A | Battery, constant | Relay coil feeds (R1, R5, fans) |

Fan fuses (maxi): size to the fans, typically 30–40 A each.

## Wiring

- Wire sizes: 8 AWG main feed; 12 AWG for F1, F2, F6, F8, F9; 14–16 AWG for the rest; 18–20 AWG
  for relay coils and ECM signals. Fans: 10–12 AWG.
- Use the RTMR's own sealed terminals and plug seals, and fill every unused cavity with a cavity
  plug, or it isn't sealed.
- Grounds: engine block to battery negative (4 AWG or larger), engine to body, ECM X1-73 to the
  engine. Relay coil grounds to the same engine ground point as the ECM.
- Label every wire at both ends with the circuit number from the factory harness where one
  exists.

## Open items

- [ ] Fans: which fans, and their current draw (sets fan relays, fuses and wire).
- [ ] Fuel pump: current draw (sets F8).
- [ ] Battery location (front or trunk): sets the main feed length and fuse location.
- [ ] Mounting spot for the engine box near the ECM.
- [x] RTMR **15303-4-0-4** bought (housing marked 15305-4). Nothing bussed, relay/fuse cover,
      5 micro relays + 10 mini fuses. Hole-by-hole wiring: `print/relay-box-wiring.pdf`.
- [ ] Check the relay pin positions with a meter before crimping (see below).

## Cavity map (back of the box)

From the Prolec/Bussmann RTMR datasheet (9004), which draws the bussed 15303-2; the letters
and rows are moulded on the back of the box. Relay *n* uses rows 2n−1 and 2n; fuse *n* uses
row *n*.

| | Column B | Column C | Column D |
|---|---|---|---|
| Relay top row (1, 3, 5, 7, 9) | 30 | no pin (plug) | 86 |
| Relay bottom row (2, 4, 6, 8, 10) | 85 | 87a (plug) | 87 |

Fuses: columns A and AA, one blade each. This build uses **AA = IN** (from the relay's 87) and
**A = OUT** (to the load). Check on the bench: with a relay in position 1, B1–C2 reads about
0 Ω (30–87a), D1–B2 reads the coil (about 60–80 Ω with the resistor relays), B1–D2 is open.

Each cavity takes one Metri-Pack 280 terminal, **12 AWG at most**, so R1's 87 and R2's 87
feed their fuses through a splice outside the box.

**Splices for R1 and R2 (outside the box).** Run a 12 AWG backbone from the relay's 87
straight to the IN of its biggest fuse, and tap the other fuses off it with staggered window
splices: strip a short window in the backbone, lay the branch alongside, crimp an open-barrel
splice clip sized for the total (about 10 AWG), solder, and cover with adhesive-lined heat
shrink. Stagger splices 1–2 in apart so the bundle stays slim.

- R1: D2 → AA1 (12 AWG backbone). Splice 1 adds AA2 (12 AWG). Splice 2 adds AA3 (14) and
  AA4 (16).
- R2: D4 → AA6 (12 AWG backbone, the 20 A 6L80 fuse). One splice adds AA5 and AA7 (16 each).
- Leave the loop 6–8 in long so a terminal can be pulled and re-pinned, tape or loom it, and
  label it.

**Relay feed fuses.** A 12 AWG feed to a relay's 30 can't be protected by the 60 A main fuse.
Feed each relay's 30 through its own **30 A fuse** at the power stud (R1–R4 now, R5 later),
12 AWG. (This replaces the earlier "10 AWG for R1": the cavities don't take it, and R1's real
load is well under 30 A.)

Part number format, as far as distributors show it (no official Eaton table found):
`15303-A-B-C`. **A** = base layout and bussing (-1, -2, -3, -5 have a fuse bus; -2, -3, -6 have
a relay bus; -4 has none). **B** = bus stud nut option (0 = none, for unbussed boxes).
**C** = cover (0 none, 3 fuse cover, 4 relay/fuse cover).
- [ ] Bench-check whether ECM X1-52 (starter) drives high or low (only if the tune cranks the
      engine).

## Sources

- [lt1swap.com: underhood fuse block X3 (factory fuses and relays)](https://lt1swap.com/2010camaro_underhood_x3.htm)
- [lt1swap.com: ECM X1/X2 pinouts](https://lt1swap.com/2010camaro_ecm_pinouts.htm)
- [lt1swap.com: fan relay wiring, ECM drives ground side](https://lt1swap.com/wiringharness.htm)
- [Bussmann RTMR 15303-5-6-4 (3 mini or 5 micro relays, 10 mini fuses)](https://automotivefuses.com.au/AutomotiveFuses/bussmann-15303-5-6-4-rtmr-15300-series-rear-terminal-mini-fuse-and-relay-panel-fuses-bussed.html)
- [Link LS harness fuse and relay box](https://dealers.us.linkecu.com/LS-Harness-Fusebox)
- [BP Automotive LS fuse/relay kits](https://www.chevyhardcore.com/?p=1343050)
