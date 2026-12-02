# Vehicle

1967 Camaro coupe with drivetrain and electronics from a 2012 Camaro SS.

| Item | Detail |
|---|---|
| Engine | L99 6.2L (2012 Camaro SS, automatic), **AFM deleted** |
| Transmission | 6L80 6-speed automatic (controller built into the transmission, on GMLAN) |
| Engine controller | 2012 ECM, **VATS disabled** in the tune |
| Wiring | Full 2012 harness available |
| Body control module | 2012 BCM available; keep or drop **undecided** |
| Gauges | Considering Dakota Digital cluster for the '67 (reads GM CAN); fully digital is an option |
| Antenna | Fender mast deleted; roof shark fin planned |

## Network

- High-speed GMLAN (500 kbps): ECM, transmission controller. The infotainment listens here.
- Single-wire GMLAN (33.3 kbps): body modules (BCM etc.). Needs a special transceiver;
  only relevant if the BCM is kept.
- The infotainment never transmits on the powertrain bus.

## Open decisions

- **BCM.** Wanted features: power windows/locks, keyless entry and start, proximity unlock.
  The 2012 Camaro BCM supports remote keyless entry but not proximity entry or push-button start
  (those came with the 2016 Camaro), and it expects the rest of the 2012 body system.
  Leaning: drop it; use classic-car aftermarket kits for windows/locks and keyless/push start.
- **Gauges.** Dakota Digital cluster (instant on, sunlight readable, independent of the Pi)
  vs fully digital on a second screen.
