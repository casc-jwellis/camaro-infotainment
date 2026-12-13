# Vehicle

1967 Camaro coupe with drivetrain and electronics from a 2012 Camaro SS.

| Item | Detail |
|---|---|
| Engine | L99 6.2L (2012 Camaro SS, automatic), **AFM parts removed** with a Texas Speed **25-DODdeleteKit** (non-AFM lifters and guides, LS3/LS7-style valley cover); still to be turned off in the tune |
| Camshaft | Texas Speed **25-TSPL99VVT-1.2** (Stage 1 VVT L99): 223°/233° at .050", .629"/.629" lift, 114° LSA (dealer listing; check the cam card). Uses the factory cam phaser, which needs a phaser limiter |
| Transmission | 6L80 6-speed automatic (controller built into the transmission, on GMLAN) |
| Engine controller | 2012 ECM, **VATS disabled** in the tune; AFM probably still on in the ECM |
| Wiring | Donor 2012 engine harness, reworked; new engine relay box (see engine-wiring.md) |
| Body control module | 2012 BCM **not used**; custom ESP32 body controller planned (see body-controller.md) |
| Gauges | Considering Dakota Digital cluster for the '67 (reads GM CAN); fully digital is an option |
| Antenna | Fender mast deleted; roof shark fin planned |

## Network

- High-speed GMLAN (500 kbps): ECM, transmission controller. The infotainment listens here.
- Body CAN (private): Pi CAN HAT channel 2 ↔ ESP32 body controller.
- The infotainment never transmits on the powertrain bus.

## Open decisions

- **Body controller.** Custom ESP32-S3 controller for windows, locks, keyless entry and
  (later) keyless start. See `body-controller.md`.
- **Gauges.** Dakota Digital cluster (instant on, sunlight readable, independent of the Pi)
  vs fully digital on a second screen.
