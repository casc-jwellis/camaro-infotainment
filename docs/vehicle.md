# Vehicle

1967 Camaro coupe with drivetrain and electronics from a 2012 Camaro SS.

| Item | Detail |
|---|---|
| Engine | L99 6.2L (2012 Camaro SS, automatic), **AFM parts removed** with a Texas Speed **25-DODdeleteKit** (non-AFM lifters and guides, LS3/LS7-style valley cover); still to be turned off in the tune |
| Camshaft | Texas Speed **25-TSPL99VVT-1.2** (Stage 1 VVT L99): 223°/233° at .050", .629"/.629" lift, 114° LSA (dealer listing; check the cam card). Uses the factory cam phaser, which needs a phaser limiter |
| Transmission | 6L80 6-speed automatic (controller built into the transmission, on GMLAN) |
| Engine controller | ACDelco **E38**, hardware 12639269, service no. 12633238, broadcast code AAR2, date code 1094. Marked "48K" on the case, likely the donor car's mileage. **VATS disabled** in the tune (per seller); AFM probably still on |
| Wiring | Donor 2012 engine harness, reworked; new engine relay box (see engine-wiring.md) |
| Body control module | 2012 BCM **not used**; custom ESP32 body controller planned (see body-controller.md) |
| Gauges | Considering Dakota Digital cluster for the '67 (reads GM CAN); fully digital is an option |
| Ignition | **No physical key.** Start/stop button and phone/NFC key via the body controller (see body-power.md) |
| Antenna | Fender mast deleted; roof shark fin planned |

## Engine build (installed by the owner, parts from Texas Speed, 2017)

| Part | Number | Notes |
|---|---|---|
| Camshaft | TSP 25-TSPL99VVT-1.2 (Stage 1 VVT) | 223°/233° at .050", .629"/.629" lift, 114° LSA, **107° intake centerline** |
| AFM delete | TSP 25-DODdeleteKit | 16 LS7-style lifters (Johnson), 4 LS2 lifter trays, LS3 valley cover (no AFM solenoids), LS7 U-shaped PCV tube, LS2 chain damper, 6.0/6.2 head gaskets, TSP head bolts |
| Valve springs | TSP polished .660" dual spring kit | PAC 97-TVS-2187P: 160 lb @ 1.800", 415 lb @ 1.150", coil bind 1.015". PRC titanium retainers, integrated seat/seals |
| Pushrods | TSP 25-7400-1 | 7.400" chromoly |
| Cam phaser limiter | COMP Cams 5456 | Limits cam phasing; retailers list about 22° for this kit. The tune must stay inside it |
| Cam bolt | GM 12682000 (L99 VVT) | |



- High-speed GMLAN (500 kbps): ECM, transmission controller. The infotainment listens here.
- Body CAN (private): Pi CAN HAT channel 2 ↔ ESP32 body controller.
- The infotainment never transmits on the powertrain bus.

## Open decisions

- **Body controller.** Custom ESP32-S3 controller for windows, locks, keyless entry and
  (later) keyless start. See `body-controller.md`.
- **Gauges.** Dakota Digital cluster (instant on, sunlight readable, independent of the Pi)
  vs fully digital on a second screen.
