import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'services/app_state.dart';
import 'services/audio.dart';
import 'services/audio_factory.dart';
import 'services/camera.dart';
import 'services/camera_factory.dart';
import 'services/hmi.dart';
import 'services/knob.dart';
import 'services/knob_factory.dart';
import 'services/media.dart';
import 'services/media_factory.dart';
import 'services/nav_factory.dart';
import 'services/navigation.dart';
import 'services/phone.dart';
import 'services/phone_factory.dart';
import 'services/vehicle.dart';
import 'services/volume_memory.dart';
import 'services/volume_store_factory.dart';
import 'shell.dart';
import 'theme.dart';

class GoHomeIntent extends Intent {
  const GoHomeIntent();
}

class CamaroHmi extends StatefulWidget {
  const CamaroHmi({super.key, this.media, this.phone, this.camera, this.knob, this.volumeStore, this.audioStore, this.nav});

  /// Override the media service (tests). Defaults to real Bluetooth on Linux.
  final MediaService? media;

  /// Override the phone service (tests). Defaults to real hands-free calling on Linux.
  final PhoneService? phone;

  /// Override the camera (tests). Defaults to the USB camera on Linux.
  final CameraService? camera;

  /// Override the knob (tests). Defaults to the USB knob on Linux.
  final KnobService? knob;

  /// Where the remembered music and call volumes are kept (tests). Defaults to a file on Linux.
  final VolumeStore? volumeStore;

  /// Where the settings (EQ, balance, fade, brightness, knob click) are kept (tests). Defaults
  /// to a file on Linux.
  final VolumeStore? audioStore;

  /// Override directions and the GPS (tests). Defaults to gpsd and the Pi's map services.
  final NavService? nav;

  @override
  State<CamaroHmi> createState() => _CamaroHmiState();
}

class _CamaroHmiState extends State<CamaroHmi> {
  // Mock services for now; AGL-backed versions (KUKSA.val, MPD, BlueZ/oFono) replace these later.
  final app = AppState();
  late final MediaService media = widget.media ?? createMediaService();
  late final PhoneService phone = widget.phone ?? createPhoneService();
  final VehicleService vehicle = MockVehicleService();
  late final CameraService camera = widget.camera ?? createCameraService();
  late final KnobService knob = widget.knob ?? createKnobService();
  late final VolumeMemory volumes = VolumeMemory(
    media: media,
    phone: phone,
    store: widget.volumeStore ?? createVolumeStore(),
  );
  late final AudioSettings audio;
  late final NavService nav = widget.nav ?? createNavService(createGps());

  @override
  void initState() {
    super.initState();
    // EQ preset, balance and fade: applied to the sound and kept on disk.
    audio = AudioSettings(
      app: app,
      output: createEqOutput(),
      store: widget.audioStore ?? createVolumeStore('settings'),
    );
  }

  @override
  void dispose() {
    volumes.dispose();
    audio.dispose();
    app.dispose();
    media.dispose();
    phone.dispose();
    vehicle.dispose();
    camera.dispose();
    knob.dispose();
    nav.dispose();
    if (widget.nav == null) nav.gps.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Hmi(
      app: app,
      media: media,
      phone: phone,
      vehicle: vehicle,
      camera: camera,
      knob: knob,
      volumes: volumes,
      nav: nav,
      child: ListenableBuilder(
        listenable: app,
        builder: (context, _) => MaterialApp(
          title: 'Camaro',
          debugShowCheckedModeBanner: false,
          theme: buildTheme(app.accent.color),
          // Rotary knob (LILYGO T-Encoder-Pro as a USB keyboard): turn = Tab / Shift+Tab,
          // press = Enter, long press = Escape (home). Tab/Enter already work in Flutter.
          shortcuts: {
            ...WidgetsApp.defaultShortcuts,
            const SingleActivator(LogicalKeyboardKey.escape): const GoHomeIntent(),
          },
          actions: {
            ...WidgetsApp.defaultActions,
            GoHomeIntent: CallbackAction<GoHomeIntent>(
              onInvoke: (_) {
                app.go(HmiPage.home);
                return null;
              },
            ),
          },
          home: const ScaledCanvas(child: Shell()),
          // Brightness: the HDMI screen's backlight can't be set from the Pi, so the app dims
          // itself with a black layer on top (touches pass through).
          builder: (context, child) => Stack(
            children: [
              child!,
              if (app.brightness < 1)
                Positioned.fill(
                  child: IgnorePointer(
                    child: ColoredBox(color: Colors.black.withValues(alpha: (1 - app.brightness) * 0.85)),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Lays the UI out at the 1024x600 design size and scales it to the real screen. A screen with a
/// different aspect ratio gets extra room in one direction instead of black bars.
class ScaledCanvas extends StatelessWidget {
  const ScaledCanvas({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: HmiColors.bg,
      child: LayoutBuilder(
        builder: (context, box) {
          final scale = min(box.maxWidth / designSize.width, box.maxHeight / designSize.height);
          final logical = Size(box.maxWidth / scale, box.maxHeight / scale);
          return FittedBox(
            fit: BoxFit.contain,
            alignment: Alignment.topLeft,
            child: SizedBox.fromSize(size: logical, child: child),
          );
        },
      ),
    );
  }
}
