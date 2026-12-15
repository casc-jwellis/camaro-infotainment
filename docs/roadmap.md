# Roadmap

1. **Bench test** – Raspberry Pi OS, then a prebuilt AGL image on Pi 5 + screen; confirm touch and Bluetooth pairing.
   - [x] Raspberry Pi OS on NVMe boots; power stable (`get_throttled` 0x0, display on its own supply)
   - [x] Touch works (USB, no driver)
   - [x] Bluetooth A2DP streaming from the Pixel, audio out the display's HDMI speakers
   - [x] Hands-free call test with a USB webcam mic (no echo cancellation yet; proper test in step 3)
   - [x] Prebuilt AGL Vimba 22.0.1 Flutter image boots from microSD (Pi OS kept on NVMe)
   - [x] Rotation fixed (`weston.ini.flutter` transform=normal); demo UI is cramped in landscape (expected)
   - [x] Touch works under AGL (screen power on the manual's marked port, see hardware.md)
   - [x] Bluetooth pairing + A2DP streaming under AGL. The Pixel only shows in AGL's scan while its
     "Pair new device" screen is open; pairing from the phone side via `bluetoothctl`
     (agent on, pairable on, discoverable on, then `trust <addr>`) worked reliably.
   - [x] Power clean under AGL with the screen on its own supply (no undervoltage in dmesg, `rpi_volt` alarm 0)
   - [ ] Official 27W supply (not urgent; for when more USB devices are added)
2. **Audio** – Sound Blaster Play! 3 output to amp, PipeWire routing.
3. **Calls** – mic + echo cancellation, HFP via oFono; test with your phone.
4. **Own build** – AGL + meta-camaro; add video playback app (GStreamer based).
5. **Media library** – NVMe mount for music/video, indexing for the media player.
6. **Car power** – ignition sense, clean shutdown, boot time tuning.
7. **Backup camera** – UVC camera view (USB webcam via ffmpeg in the app now; GStreamer on AGL if ffmpeg isn't there), mirrored, with parking guide lines; auto-switch on the reverse-light signal via GPIO.
8. **Vehicle data** – CAN HAT on GMLAN (listen-only), decode ECM/TCM messages into AGL's vehicle data service (KUKSA.val); gauge/trip/diagnostic screens, trouble codes.
9. **Navigation** – USB GPS (gpsd), offline maps for the whole US, search and turn-by-turn (`nav/`).
   - [x] App: Map page, search with on-screen keyboard, places nearby, route preview, turn-by-turn, re-routing, arrival, recent destinations, demo drive. Tested on a computer with a made-up town and real Valhalla/search services
   - [x] Map build (`nav/build-maps.sh`, on a PC) and Pi install (`nav/install-nav.sh`: gpsd, clock from GPS, Valhalla and search services)
   - [x] Oklahoma test maps on the Pi: map with street and town names, search and directions working. Confirmed on the Pi
   - [ ] GPS receiver bought and fitted; first drive with real GPS
   - [x] US maps built (about 44 GB) and copied to the Pi; map, search and directions working. Confirmed on the Pi
   - [ ] Knob on the map page (zoom), spoken directions, next turn on the Home screen
   - [ ] For the AGL build: the services and gpsd in `meta-camaro`
10. **Install** – fascia, wiring, noise fixes.
11. **Look and feel** – Camaro-themed UI.
   - [x] First landscape UI (`ui/camaro_hmi`, Flutter 3.38.3 to match AGL Vimba): Home, Media,
     Phone, Vehicle, Camera, Settings, call screen, auto reverse view; 1967 paint colors as
     accent; mock data behind service interfaces; knob = Tab/Enter/Escape
   - [x] Runs on the Pi under Raspberry Pi OS (see ui/camaro_hmi/README.md)
   - [x] Real Bluetooth music: BlueZ/AVRCP over D-Bus (track info, play/pause/skip, phone volume); confirmed on the Pi with the Pixel 9 Pro, no console errors
   - [x] Auto-start at boot on Raspberry Pi OS: full screen, hidden pointer, restart on crash (`pi/install-autostart.sh`)
   - [x] Real hands-free calls: PipeWire telephony API on Pi OS, oFono on AGL. App re-requests the HFP link when the phone is connected without it. Confirmed on the Pi: incoming, answer, mute, hang up.
   - [x] Live backup camera: USB (UVC) camera through ffmpeg as MJPEG, mirrored, guide lines; runs only while shown (+30 s). Confirmed on the Pi with a USB webcam. Reverse trigger still simulated (GPIO at step 7)
   - [x] Phone contacts and call history (PBAP via obexd): Contacts tab, phone's call history as Recents, caller names, starred/most-called as Favorites. Confirmed on the Pi (368 numbers, 50 calls). Contact search (on-screen A–Z keyboard); Home call button calls back the most recent call
   - [x] Knob firmware step 1 (`knob/`): T-Encoder-Pro reports turn/press/hold over USB serial; the app uses it as a contextual volume knob (call volume during calls, else music; press = play/pause or answer, hold = hang up). Firmware 1.1 on the knob: music volume, call volume (via the call audio stream), press = answer, hold = hang up confirmed on the Pi
   - [x] Knob firmware 1.2: round screen shows what a press does (from `mode` lines the app sends), dimming and pixel shift against burn-in; press = hang up during a call. Confirmed on the knob
   - [x] Separate remembered music and call volumes, put back when switching modes and after restarts (saved on the Pi). Confirmed on the Pi
   - [x] EQ presets and balance applied by PipeWire (filter chain, `pi/install-audio.sh`), saved across restarts; knob firmware 1.5: swipe up / down on the knob screen picks volume / EQ / balance, turning applies it. Confirmed on the Pi. For the AGL build: add the EQ config to `meta-camaro`. Fade: needs a 4-channel sound card
   - [x] Knob firmware 1.6: screen and knob brightness on the knob, buzzer click for swipes/taps, swipe right/left = next/previous track, tap = mute music / microphone, swipe down = decline. Settings saved in `settings.json`. Confirmed on the knob. Screen brightness is a software dimmer (the HDMI screen has no backlight control); use the real backlight on the final display
   - [ ] Interior lights on the knob, once the body controller exists
   - [x] Knob firmware 1.4: the app's own icons (no text) and a music volume arc in the accent color (none around the Hang up button). Confirmed on the knob
   - [ ] Real services: KUKSA.val (vehicle), MPD/GStreamer (library, video)
   - [ ] Package into our AGL image (meta-flutter recipe) at step 4
