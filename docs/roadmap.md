# Roadmap

1. **Bench test** – Raspberry Pi OS, then a prebuilt AGL image on Pi 5 + screen; confirm touch and Bluetooth pairing.
   - [x] Raspberry Pi OS on NVMe boots; power stable (`get_throttled` 0x0, display on its own supply)
   - [x] Touch works (USB, no driver)
   - [x] Bluetooth A2DP streaming from the Pixel, audio out the display's HDMI speakers
   - [x] Hands-free call test with a USB webcam mic (no echo cancellation yet; proper test in step 3)
   - [ ] Prebuilt AGL image (on a separate microSD so Pi OS on the NVMe is kept; see build.md)
2. **Audio** – Sound Blaster Play! 3 output to amp, PipeWire routing.
3. **Calls** – mic + echo cancellation, HFP via oFono; test with your phone.
4. **Own build** – AGL + meta-camaro; add video playback app (GStreamer based).
5. **Media library** – NVMe mount for music/video, indexing for the media player.
6. **Car power** – ignition sense, clean shutdown, boot time tuning.
7. **Backup camera** – UVC camera view (GStreamer), mirrored, with parking guide lines; auto-switch on the reverse-light signal via GPIO.
8. **Vehicle data** – CAN HAT on GMLAN (listen-only), decode ECM/TCM messages into AGL's vehicle data service (KUKSA.val); gauge/trip/diagnostic screens, trouble codes.
9. **Install** – fascia, wiring, noise fixes.
10. **Look and feel** – Camaro-themed UI.
